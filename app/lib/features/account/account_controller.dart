import 'dart:convert';

import 'package:get/get.dart';

import '../../core/config.dart';
import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../models/customer.dart';
import '../../models/payment.dart';
import '../../models/rd_account.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/local_db.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// RD account page: account + mahine ka calendar + entries. Calendar net se aata hai;
/// ek baar dekha mahina phone me rehta hai (offline "purana data" ke saath dikhta hai).
class AccountController extends GetxController {
  late final int id = int.parse(Get.parameters['id'] ?? '0');

  final account = Rxn<RdAccount>();
  final customer = Rxn<Customer>();
  final holders = <String>[].obs; // parivaar: customer ke khaton ke khata-dharak (entry badlo me "kisne diya")
  final error = ''.obs;

  final month = Fmt.todayIndia().obs; // mahine ka koi bhi din
  final monthData = Rxn<Map<String, dynamic>>();
  final monthLoading = false.obs;
  final monthError = ''.obs;
  final monthSavedAt = Rxn<DateTime>(); // != null => phone me rakha purana data

  final entries = <Payment>[].obs;
  final hasMoreEntries = false.obs;

  ApiService get _api => Get.find<ApiService>();
  LocalDb get _db => Get.find<LocalDb>();
  bool get isAdmin => Get.find<AuthService>().user.value?.isAdmin ?? false;

  /// Customer (A8): sirf dekhna; data seedha server se (/api/me), phone me nahi rakhte.
  bool get isCustomer => Get.find<AuthService>().user.value?.isCustomer ?? false;

  /// Collector apni cash entry ka amount badal sakta hai (server rokta hai jab us din ka cash admin ko de diya).
  bool canEditOwn(Payment p) {
    final u = Get.find<AuthService>().user.value;
    return u != null && u.isCollector && !p.isOnline && p.json['collected_by'] == u.id;
  }
  int _entriesPage = 1;
  final complaining = false.obs;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    if (isCustomer) return _loadForCustomer();
    await _readLocal();
    loadMonth();
    try {
      await Get.find<SyncService>().saveAccount(await _api.getAccount(id));
      await _readLocal();
      if (account.value == null) error.value = S.notFound;
    } on AppError catch (e) {
      if (account.value == null) error.value = e.message;
    }
  }

  Future<void> _loadForCustomer() async {
    error.value = '';
    try {
      final me = await _api.myInfo();
      final acc = (me['accounts'] as List).map((e) => Map<String, dynamic>.from(e as Map)).where((a) => a['id'] == id);
      if (acc.isEmpty) {
        error.value = S.notFound;
        return;
      }
      customer.value = Customer({'id': acc.first['customer_id'], 'name': me['name'], 'mobile': me['mobile']});
      account.value = RdAccount(acc.first);
      loadMonth();
      await loadEntries();
    } on AppError catch (e) {
      error.value = e.message;
    }
  }

  Future<void> _readLocal() async {
    final rows = await _db.query('rd_accounts', where: 'id = ?', args: [id]);
    account.value = rows.isEmpty ? null : RdAccount.fromDb(rows.first);
    final a = account.value;
    if (a != null) {
      final c = await _db.query('customers', where: 'id = ?', args: [a.customerId]);
      customer.value = c.isEmpty ? null : Customer.fromDb(c.first);
      final accs = await _db.query('rd_accounts', where: 'customer_id = ?', args: [a.customerId]);
      final head = (customer.value?.name ?? '').toLowerCase();
      final names = accs.map((r) => (RdAccount.fromDb(r).holderName ?? '').trim());
      holders.assignAll({for (final n in names) if (n.isNotEmpty && n.toLowerCase() != head) n});
    }
    await loadEntries();
  }

  // ---------------------------------------------------------------- mahina

  String get monthKey => Fmt.apiMonth(month.value);
  String get _cacheKey => 'month_${id}_$monthKey';

  DateTime get _firstMonth {
    final d = DateTime.tryParse(account.value?.openingDate ?? '');
    return d == null ? DateTime(2000) : DateTime(d.year, d.month);
  }

  DateTime get _lastMonth {
    final d = DateTime.tryParse(account.value?.maturityDate ?? '');
    final t = Fmt.todayIndia();
    return d == null ? DateTime(t.year + 5, t.month) : DateTime(d.year, d.month);
  }

  bool get canPrev => DateTime(month.value.year, month.value.month).isAfter(_firstMonth);
  bool get canNext => DateTime(month.value.year, month.value.month).isBefore(_lastMonth);

  void changeMonth(int delta) {
    if ((delta < 0 && !canPrev) || (delta > 0 && !canNext)) return;
    month.value = DateTime(month.value.year, month.value.month + delta);
    loadMonth();
  }

  Future<void> loadMonth() async {
    final key = _cacheKey;
    monthError.value = '';
    monthLoading.value = true;
    final cached = await _db.getMeta(key);
    if (cached != null) {
      final m = Map<String, dynamic>.from(jsonDecode(cached) as Map);
      monthData.value = Map<String, dynamic>.from(m['data'] as Map);
      monthSavedAt.value = DateTime.tryParse(m['saved_at'] as String? ?? '');
    } else {
      monthData.value = null;
    }
    try {
      final data = isCustomer ? await _api.myMonth(id, monthKey) : await _api.getMonth(id, monthKey);
      if (key != _cacheKey) return; // user aage badh gaya
      monthData.value = data;
      monthSavedAt.value = null;
      await _db.setMeta(key, jsonEncode({'saved_at': DateTime.now().toUtc().toIso8601String(), 'data': data}));
    } on AppError catch (e) {
      if (key == _cacheKey && monthData.value == null) monthError.value = e.isOffline ? S.calendarOffline : e.message;
    } finally {
      if (key == _cacheKey) monthLoading.value = false;
    }
  }

  List<Map<String, dynamic>> get days =>
      ((monthData.value?['days'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  /// Din par tap: due, aaya, aur paisa kis tareekh ko mila (8 tarikh ko 1-8 ka ek saath aaya to "mila 08-12").
  void showDay(Map<String, dynamic> d) => toast(S.dayInfo(
      d['weekday'] as String? ?? '',
      Fmt.shortDate(d['date']),
      Fmt.rupees(d['due']),
      Fmt.rupees(d['paid']),
      ((d['received_on'] as List?) ?? const []).map(Fmt.date).join(', '),
      online: (Fmt.toPaise('${d['online'] ?? 0}') ?? 0) > 0 ? Fmt.rupees('${d['online']}') : null));

  /// Is mahine ke dino me "Online diya" (statement baaki) ka andaza — calendar me halka neela.
  int get monthOnlinePaise => Fmt.toPaise('${monthData.value?['online'] ?? 0}') ?? 0;

  // ---------------------------------------------------------------- entries (customer ki, phone me 3 mahine)

  Future<void> loadEntries({bool more = false}) async {
    if (isCustomer) {
      _entriesPage = more ? _entriesPage + 1 : 1;
      final page = await _api.myPayments(page: _entriesPage, accountId: id);
      final list = (page['items'] as List).map((e) => Payment(Map<String, dynamic>.from(e as Map))).toList();
      more ? entries.addAll(list) : entries.assignAll(list);
      hasMoreEntries.value = page['has_next'] == true;
      return;
    }
    // entry customer ki hoti hai (paisa uske saare khaton me) — isliye customer ki saari entries
    final rows = await _db.query('payments',
        where: 'customer_id = ? OR rd_account_id = ?',
        args: [account.value?.customerId ?? -1, id],
        orderBy: 'synced ASC, received_on DESC, id DESC', // sync baaki wali sabse upar
        limit: Config.pageSize + 1,
        offset: more ? entries.length : 0);
    final page = rows.take(Config.pageSize).map(Payment.fromDb).toList();
    hasMoreEntries.value = rows.length > Config.pageSize;
    more ? entries.addAll(page) : entries.assignAll(page);
  }

  // ---------------------------------------------------------------- actions

  Future<void> openQr() => Get.toNamed(Routes.qr(account.value?.customerId ?? 0), arguments: isCustomer
      ? {'name': customer.value?.name, 'daily': account.value?.daily}
      : null)!;

  // ---------------------------------------------------------------- entry badlo (admin; collector apni) / hatao (admin)

  final changing = false.obs;

  /// body: amount (+ received_on, mode — sirf admin) + reason (dropdown). Paisa kabhi mana nahi (purane din pehle).
  Future<void> editEntry(Payment p, Map<String, dynamic> body) => _change(() async {
        final r = await _api.editPayment(p.json['id'] as int, body);
        await _db.insert('payments', Payment.fromJson(r).toDb());
        toast(S.entryChanged);
      });

  Future<void> deleteEntry(Payment p, String reason) => _change(() async {
        await _api.deletePayment(p.json['id'] as int, reason);
        await _db.delete('payments', where: 'client_id = ?', args: [p.clientId]);
        toast(S.entryDeleted);
      });

  /// Entry ki poori history (kab, kisne, kya, kyun). Net chahiye; galti => toast + null.
  Future<List<Map<String, dynamic>>?> history(Payment p) async {
    try {
      return await _api.paymentHistory(p.json['id'] as int);
    } on AppError catch (e) {
      toast(e.message);
      return null;
    }
  }

  Future<void> _change(Future<void> Function() f) async {
    if (changing.value) return;
    changing.value = true;
    try {
      await f();
      await Get.find<SyncService>().saveAccount(await _api.getAccount(id)); // naya hisaab
      await _readLocal();
      loadMonth();
      await loadEntries();
    } on AppError catch (e) {
      toast(e.message);
    } finally {
      changing.value = false;
    }
  }

  /// Customer: shikayat (kisi entry ke baare me ho to paymentId).
  Future<bool> complain(String text, {int? paymentId}) async {
    if (complaining.value) return false;
    complaining.value = true;
    try {
      await _api.newComplaint(text, paymentId: paymentId);
      toast(S.complaintSent);
      return true;
    } on AppError catch (e) {
      toast(e.message);
      return false;
    } finally {
      complaining.value = false;
    }
  }

  Future<void> newEntry() async {
    await Get.toNamed(Routes.entryFor(account.value!.customerId));
    await _readLocal();
    loadMonth();
  }

  Future<void> edit() async {
    final r = await Get.toNamed(Routes.accountFormEdit(id));
    if (r == 'closed') {
      Get.back();
    } else if (r == true) {
      await load();
    }
  }
}
