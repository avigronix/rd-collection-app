import 'dart:async';
import 'dart:convert';

import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../../core/config.dart';
import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/routes.dart';
import '../../core/ui.dart';
import '../../models/customer.dart';
import '../../models/rd_account.dart';
import '../../services/api_client.dart';
import '../../services/local_db.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// Aaj ki list ki ek row: customer, uske chalu account, kul baaki, aaj kya hua (cash / online bataya / nahi diya).
class TodayRow {
  const TodayRow(this.customer, this.accounts, this.baakiPaise, this.cashPaise, this.visit, {this.claimPaise = 0});

  final Customer customer;
  final List<RdAccount> accounts;
  final int baakiPaise;
  final int cashPaise; // aaj ki entry (phone me)
  final Map<String, dynamic>? visit; // aaj ka aakhri visit: {result, amount}
  final int claimPaise; // "Online diya" jo bank statement me abhi nahi aaya (baaki kam nahi hota)

  bool get done => cashPaise > 0 || visit != null;
}

/// Vasuli wale ka "Aaj": apne customer (phone ke data se, bina net bhi). Jo abhi baaki hain wo upar.
/// Har ghar par nateeja: Cash (entry) / Online (QR) diya / Nahi diya.
class TodayController extends GetxController {
  final search = TextEditingController();
  final query = ''.obs;
  final rows = <TodayRow>[].obs;
  final hasMore = false.obs;
  final loaded = false.obs;
  final total = 0.obs;
  final doneCount = 0.obs;
  final saving = false.obs;
  bool _loadingMore = false;

  LocalDb get _db => Get.find<LocalDb>();
  SyncService get sync => Get.find<SyncService>();
  String get today => Fmt.apiDate(Fmt.todayIndia());

  static const _band = "('discontinued','matured','closed')";

  @override
  void onInit() {
    super.onInit();
    debounce(query, (_) => load(), time: Config.searchDebounce);
    ever(sync.changed, (_) => load());
    load();
  }

  static const _sql = '''
    SELECT c.json, COALESCE(SUM(a.baaki_paise), 0) AS baaki,
      (EXISTS(SELECT 1 FROM payments p WHERE p.customer_id = c.id AND p.received_on = ?1)
        OR EXISTS(SELECT 1 FROM visits v WHERE v.customer_id = c.id AND v.visit_on = ?1)) AS done
    FROM customers c JOIN rd_accounts a ON a.customer_id = c.id AND a.status NOT IN $_band
    WHERE c.name LIKE ?2 OR c.mobile LIKE ?3 OR c.village LIKE ?2
    GROUP BY c.id
    ORDER BY done, baaki = 0, c.name COLLATE NOCASE LIMIT ?4 OFFSET ?5''';

  Future<void> load({bool more = false}) async {
    if (more && (_loadingMore || !hasMore.value)) return;
    _loadingMore = more;
    final q = query.value.trim();
    final result = await _db.rawQuery(_sql, [
      today, '%$q%', '%${q.replaceAll(RegExp(r'\s'), '')}%', Config.pageSize + 1, more ? rows.length : 0,
    ]);
    final page = await _rows(result.take(Config.pageSize).toList());
    hasMore.value = result.length > Config.pageSize;
    more ? rows.addAll(page) : rows.assignAll(page);
    if (!more) await _counts();
    loaded.value = true;
    _loadingMore = false;
  }

  /// Page ke customers ke account, aaj ki entry aur visit — teen chhoti query.
  Future<List<TodayRow>> _rows(List<Map<String, Object?>> result) async {
    if (result.isEmpty) return [];
    final customers = [for (final r in result) Customer.fromDb(r)];
    final ids = customers.map((c) => c.id).join(',');
    final accounts = (await _db.query('rd_accounts',
            where: 'customer_id IN ($ids) AND status NOT IN $_band', orderBy: 'serial_no'))
        .map(RdAccount.fromDb)
        .toList();
    final payments = LocalDb.jsonRows(
        await _db.query('payments', where: 'customer_id IN ($ids) AND received_on = ?', args: [today]));
    final claimsText = await _db.getMeta('claims');
    final claims = claimsText == null ? const {} : jsonDecode(claimsText) as Map;
    final visits = LocalDb.jsonRows(await _db.query('visits',
        where: 'customer_id IN ($ids) AND visit_on = ?', args: [today], orderBy: 'rowid'));
    return [
      for (var i = 0; i < customers.length; i++)
        TodayRow(
          customers[i],
          accounts.where((a) => a.customerId == customers[i].id).toList(),
          result[i]['baaki'] as int,
          payments
              .where((p) => p['customer_id'] == customers[i].id && p['mode'] == 'cash')
              .fold(0, (s, p) => s + (Fmt.toPaise(p['amount'].toString()) ?? 0)),
          _last(visits.where((v) => v['customer_id'] == customers[i].id)),
          claimPaise: Fmt.toPaise('${claims['${customers[i].id}'] ?? 0}') ?? 0,
        ),
    ];
  }

  static Map<String, dynamic>? _last(Iterable<Map<String, dynamic>> list) => list.isEmpty ? null : list.last;

  Future<void> _counts() async {
    final r = await _db.rawQuery('''
      SELECT COUNT(*) AS n, COALESCE(SUM(done), 0) AS d FROM (
        SELECT (EXISTS(SELECT 1 FROM payments p WHERE p.customer_id = c.id AND p.received_on = ?1)
          OR EXISTS(SELECT 1 FROM visits v WHERE v.customer_id = c.id AND v.visit_on = ?1)) AS done
        FROM customers c WHERE EXISTS(SELECT 1 FROM rd_accounts a WHERE a.customer_id = c.id AND a.status NOT IN $_band))''',
        [today]);
    total.value = r.first['n'] as int;
    doneCount.value = r.first['d'] as int;
  }

  Future<void> refreshFromServer() async {
    try {
      await sync.syncNow();
    } on AppError catch (e) {
      toast(e.message);
    }
  }

  Future<void> openEntry(Customer c) async {
    await Get.toNamed(Routes.entryFor(c.id));
    load();
  }

  Future<void> openKhata(Customer c) async {
    await Get.toNamed(Routes.customer(c.id));
    load();
  }

  /// "Online (QR) diya" / "Nahi diya": phone me save + outbox (net ho to turant chala jata hai).
  /// Ye paisa nahi hai — online wala bank statement se pakka hota hai.
  Future<void> saveVisit(Customer c, String result, {String? amount, String? note}) async {
    if (saving.value) return;
    if (c.localOnly) return toast(S.syncFirstVisit); // customer abhi server par nahi bana
    saving.value = true;
    try {
      final id = const Uuid().v4();
      final data = {
        'client_id': id,
        'customer_id': c.id,
        'result': result,
        'amount': ?amount,
        'visit_on': today,
        'device_time': DateTime.now().toUtc().toIso8601String(),
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      };
      await _db.outboxAdd(id, 'visit', data);
      await _db.insert('visits',
          {'client_id': id, 'id': null, 'customer_id': c.id, 'visit_on': today, 'synced': 0, 'json': jsonEncode(data)});
      await sync.refreshPending();
      await load();
      unawaited(sync.syncQuietly());
    } finally {
      saving.value = false;
    }
  }

  @override
  void onClose() {
    search.dispose();
    super.onClose();
  }
}
