import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/formatters.dart';
import '../../core/hisaab.dart';
import '../../core/message_text.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../models/customer.dart';
import '../../models/payment.dart';
import '../../models/rd_account.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/local_db.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// Nayi entry — CUSTOMER ki (admin + collector). Paisa uske saare khaton me purane din pehle (core/hisaab.dart).
/// Amount likhte hi calendar bharta dikhta hai (net ho ya na ho, phone ka hisaab). Collector: date hamesha aaj.
/// Net hai => seedha server (pakka hisaab). Net nahi / server band => phone me save + outbox
/// (same client_id, isliye kabhi do baar nahi judegi). Dono me raseed turant.
class EntryController extends GetxController {
  final int customerId = int.parse(Get.parameters['customer_id'] ?? '0');

  final customer = Rxn<Customer>();
  final accounts = <RdAccount>[].obs; // customer ke khate (band bhi — purana hisaab), purane pehle
  final collectors = <Map<String, dynamic>>[].obs;
  final loaded = false.obs;

  final amount = TextEditingController();
  final reason = TextEditingController();
  final note = TextEditingController();
  final mode = 'cash'.obs; // cash | online (collector: sirf cash)
  final collectedBy = Rxn<int>(); // null = khud
  final paidBy = Rxn<String>(); // parivaar: aaj kisne diya (null = customer khud). Sirf likha rehta hai
  final receivedOn = Fmt.todayIndia().obs; // collector: badal nahi sakta

  // hisaab (har akshar par, phone me)
  final result = Rxn<HisaabResult>();
  final shownAccount = Rxn<int>(); // calendar kis khate ka
  final shownMonth = DateTime(Fmt.todayIndia().year, Fmt.todayIndia().month).obs;
  bool _skipSundays = false;

  final saving = false.obs;
  final error = ''.obs;

  // ek screen = ek entry: retry par wahi client_id + raseed no. (server do baar nahi jodega)
  final String clientId = const Uuid().v4();
  String? _receiptNo;
  Map<String, String> _templates = const {};

  ApiService get _api => Get.find<ApiService>();
  LocalDb get _db => Get.find<LocalDb>();
  AuthService get _auth => Get.find<AuthService>();
  bool get isAdmin => _auth.user.value?.isAdmin ?? false;
  bool get isToday => receivedOn.value == Fmt.todayIndia();

  int? get amountPaise {
    final p = Fmt.toPaise(amount.text);
    return p == null || p <= 0 ? null : p;
  }

  List<Map<String, dynamic>> get _jsons => accounts.map((a) => a.json).toList();
  List<RdAccount> get openAccounts => accounts.where((a) => !a.isBand).toList();
  Map<int, String> get labels => {for (final a in accounts) a.id: a.label};

  /// "Paisa kisne diya" ke naam: khaton ke khata-dharak (biwi, bhai...). Khaali = chips nahi dikhte.
  List<String> get payers {
    final head = (customer.value?.name ?? '').toLowerCase();
    final out = <String>[];
    for (final a in openAccounts) {
      final h = (a.holderName ?? '').trim();
      if (h.isNotEmpty && h.toLowerCase() != head && !out.contains(h)) out.add(h);
    }
    return out;
  }

  /// Saare khate band: collector entry nahi kar sakta; admin wajah ke saath.
  bool get allBand => accounts.isNotEmpty && openAccounts.isEmpty;
  bool get blocked => accounts.isEmpty || (allBand && !isAdmin);
  bool get needReason => allBand && isAdmin;

  /// Roz kitna aana hai: aaj chal rahe har khate ka roz ka amount (paise). Ek se zyada ho tabhi dikhate hain.
  List<(RdAccount, int)> get dailyParts => [
        for (final a in openAccounts)
          if (Hisaab.runningOn(a.json, Fmt.todayIndia())) (a, Fmt.toPaise(a.json['daily_amount'].toString()) ?? 0),
      ];

  /// Khate jinke due abhi shuru nahi hue (purani kisht jama): "RD ..9123: 01-01-2027 se".
  List<RdAccount> get notStarted => [
        for (final a in openAccounts)
          if (DateTime.parse(a.duesFrom).isAfter(Fmt.todayIndia())) a,
      ];

  /// Kis khate me kitna (preview + raseed): [{label, days "16–19 Dec", amount, till}].
  /// till = is entry ke baad khata kis din tak poora bhara (filled = entry ke baad ka bharaav).
  List<Map<String, String>> splitRows(List<(int, DateTime, int)> parts, Map<(int, DateTime), int> filled) {
    final byId = {for (final a in accounts) a.id: a};
    final till = Hisaab.paidTill(_jsons, filled, skipSundays: _skipSundays);
    return [
      for (final e in Hisaab.group(parts).entries)
        {
          'label': byId[e.key]?.label ?? '',
          'days': Hisaab.daysRange(e.value),
          'amount': Fmt.paiseToText(e.value.fold(0, (s, v) => s + v.$2)),
          if (till[e.key] != null) 'till': Fmt.apiDate(till[e.key]!),
        },
    ];
  }

  /// Amount likhte hi: is entry ka paisa khata-wise (phone ka hisaab).
  List<Map<String, String>> get split {
    final r = result.value;
    return r == null || amountPaise == null ? const [] : splitRows(r.parts, r.after);
  }

  /// Jodne ka text: "₹600 = 1–6 Dec ₹600".
  String get hisaabText {
    final r = result.value, amt = amountPaise;
    return r == null || amt == null ? '' : Hisaab.text(amt, r, labels);
  }

  @override
  void onInit() {
    super.onInit();
    amount.addListener(recalc);
    load();
  }

  Future<void> load() async {
    await _loadLocal();
    if (customer.value == null) {
      error.value = S.notFound;
      return;
    }
    _skipSundays = await _db.getMeta('skip_sundays') == 'true';
    final t = await _db.getMeta('templates');
    if (t != null) _templates = Map<String, String>.from(jsonDecode(t) as Map);
    loaded.value = true;
    recalc();
    if (isAdmin) await _loadCollectors();
    await _refreshFromServer();
  }

  Future<void> _loadLocal() async {
    final c = await _db.query('customers', where: 'id = ?', args: [customerId]);
    if (c.isNotEmpty) customer.value = Customer.fromDb(c.first);
    final rows = await _db.query('rd_accounts', where: 'customer_id = ?', args: [customerId]);
    final list = Hisaab.ordered([for (final r in rows) RdAccount.fromDb(r).json]);
    accounts.assignAll(list.map(RdAccount.fromJson));
    final open = openAccounts;
    if (shownAccount.value == null || !accounts.any((a) => a.id == shownAccount.value)) {
      shownAccount.value = (open.isNotEmpty ? open.first : accounts.firstOrNull)?.id;
    }
  }

  /// Net ho to customer + khaton ka taaza hisaab (doosre phone ki entry bhi gine). Net nahi => phone wala.
  Future<void> _refreshFromServer() async {
    if (customerId < 0) return; // abhi server par nahi bana
    try {
      await Get.find<SyncService>().saveCustomer(await _api.getCustomer(customerId));
      await _loadLocal();
      recalc();
    } on AppError {
      // phone ka data hi theek
    }
  }

  /// Vasuli wale (admin ke liye). Net nahi => pichhli baar wali list.
  Future<void> _loadCollectors() async {
    final cached = await _db.getMeta('collectors');
    if (cached != null) collectors.assignAll((jsonDecode(cached) as List).map((e) => Map<String, dynamic>.from(e as Map)));
    try {
      final page = await _api.getUsers(role: 'collector');
      final list = (page['items'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((u) => u['active'] == true)
          .map((u) => {'id': u['id'], 'name': u['name']})
          .toList();
      collectors.assignAll(list);
      await _db.setMeta('collectors', jsonEncode(list));
    } on AppError {
      // purani list hi theek
    }
  }

  /// Amount badla => hisaab dobara (phone me, turant). Calendar us mahine par jahan naya paisa gaya.
  void recalc() {
    error.value = '';
    if (accounts.isEmpty) return;
    final r = Hisaab.run(_jsons, amountPaise ?? 0, skipSundays: _skipSundays);
    result.value = r;
    if (r.parts.isNotEmpty) {
      final last = r.parts.last;
      shownAccount.value = last.$1;
      shownMonth.value = DateTime(last.$2.year, last.$2.month);
    }
  }

  void setMode(String m) => mode.value = m;

  void showAccount(int id) => shownAccount.value = id;

  void moveMonth(int delta) => shownMonth.value = DateTime(shownMonth.value.year, shownMonth.value.month + delta);

  /// Calendar ke din (dikh rahe khate + mahine ke), naye bhare din `new: true`.
  List<Map<String, dynamic>> get calendarDays {
    final r = result.value;
    final acc = accounts.firstWhereOrNull((a) => a.id == shownAccount.value);
    if (r == null || acc == null) return const [];
    return Hisaab.monthDays(acc.json, shownMonth.value, Fmt.todayIndia(),
        filled: r.after, before: r.before, skipSundays: _skipSundays);
  }

  /// Server ko jaane wala data (POST /api/payments jaisa).
  Map<String, dynamic> body() {
    final c = customer.value!;
    return {
      'client_id': clientId,
      if (c.localOnly) 'customer_client_id': c.clientId else 'customer_id': c.id,
      'amount': Fmt.paiseToText(amountPaise ?? 0),
      'mode': isAdmin ? mode.value : 'cash',
      'received_on': Fmt.apiDate(isAdmin ? receivedOn.value : Fmt.todayIndia()),
      if (isAdmin && mode.value == 'cash' && collectedBy.value != null) 'collected_by': collectedBy.value,
      if (needReason && reason.text.trim().isNotEmpty) 'reason': reason.text.trim(),
      if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
      if (paidBy.value != null) 'paid_by_name': paidBy.value,
    };
  }

  // ---------------------------------------------------------------- save

  Future<void> save({required bool send}) async {
    if (saving.value || blocked) return;
    error.value = '';
    final amt = amountPaise;
    if (amt == null) return _fail(S.enterAmount);
    if (needReason && reason.text.trim().length < 3) return _fail(S.reasonNeeded);

    saving.value = true;
    try {
      _receiptNo ??= await _nextReceiptNo();
      final data = {
        ...body(),
        'receipt_no': _receiptNo,
        'device_time': DateTime.now().toUtc().toIso8601String(),
        'message_sent': send,
      };
      Map<String, dynamic>? server;
      if (!customer.value!.localOnly) {
        try {
          server = await _api.createPayment(data);
        } on AppError catch (e) {
          if (!e.isOffline) return _fail(e.message);
        }
      }
      final text = hisaabText;
      final synced = server != null;
      synced ? await _savedOnServer(server) : await _savedOffline(data);
      HapticFeedback.mediumImpact();
      final sync = Get.find<SyncService>();
      sync.changed.value++;
      if (!synced) await sync.refreshPending(); // badge: "N sync baaki"
      _showReceipt(server, data, text, send: send);
    } finally {
      saving.value = false;
    }
  }

  Future<void> _savedOnServer(Map<String, dynamic> server) async {
    await _db.insert('payments', Payment.fromJson(server).toDb());
    await _refreshFromServer();
  }

  /// Phone me: outbox (server ko jayegi) + entries list ("Sync baaki") + khaton ka naya jod (andaza).
  Future<void> _savedOffline(Map<String, dynamic> data) async {
    await _db.outboxAdd(clientId, 'payment', data);
    await _db.insert(
        'payments',
        Payment({
          ...data,
          'id': null,
          'customer_id': customer.value!.id,
          'collector_name': data['mode'] == 'online' ? 'Online' : _liya(),
          'allocation_text': hisaabText,
          'shares': {
            for (final e in Hisaab.group(result.value?.parts ?? const []).entries)
              '${e.key}': Fmt.paiseToText(e.value.fold(0, (s, v) => s + v.$2)),
          },
          'edited': false,
          'active': true,
        }, synced: false)
            .toDb());
    final r = result.value;
    if (r != null) {
      for (final a in accounts) {
        final updated = Hisaab.summary(a.json, r.after, Fmt.todayIndia(), skipSundays: _skipSundays);
        await _db.insert('rd_accounts', RdAccount.fromJson(updated).toDb());
      }
      await _loadLocal();
    }
  }

  /// Phone ka raseed no.: phone ki pehchaan ke 4 akshar + ginti (jaise 7F3A-12). Logout par bhi ginti nahi mitti.
  Future<String> _nextReceiptNo() async {
    final n = int.parse(await _db.getMeta('receipt_counter') ?? '0') + 1;
    await _db.setMeta('receipt_counter', '$n');
    final dev = _auth.deviceId.replaceAll('-', '').toUpperCase();
    final no = '${dev.substring(0, dev.length < 4 ? dev.length : 4)}-$n';
    await _db.setMeta('last_receipt_no', no); // sync par admin ko dikhta hai (phone badalte waqt)
    return no;
  }

  String _liya() {
    if (!isAdmin) return _auth.user.value?.name ?? '';
    final id = collectedBy.value;
    if (id == null) return _auth.user.value?.name ?? '';
    return collectors.firstWhereOrNull((c) => c['id'] == id)?['name'] as String? ?? '';
  }

  void _showReceipt(Map<String, dynamic>? server, Map<String, dynamic> data, String localText, {required bool send}) {
    final c = customer.value!;
    final online = data['mode'] == 'online';
    final allocation = (server?['allocation_text'] as String?) ?? localText;
    final baaki = openAccounts.fold(0, (s, a) => s + a.baakiPaise);
    // kis khate me kitna: server ne baanta ho to wahi, warna phone ka hisaab. "Kab tak bhara" = khaton ka abhi ka jod.
    final List<(int, DateTime, int)> parts = server == null
        ? (result.value?.parts ?? const <(int, DateTime, int)>[])
        : [
            for (final a in (server['allocations'] as List? ?? const []).cast<Map>())
              (a['rd_account_id'] as int, DateTime.parse(a['for_date'] as String), Fmt.toPaise('${a['amount']}') ?? 0),
          ];
    final int extra = (Fmt.toPaise(data['amount'] as String) ?? 0) - parts.fold<int>(0, (s, p) => s + p.$3);
    final filled = Hisaab.fill(Hisaab.slots(_jsons, skipSundays: _skipSundays), Hisaab.jamaApp(_jsons));
    final split = splitRows(parts, filled);
    String? link;
    if (send && c.hasMobile) {
      final text = MessageText.forPayment(
        templates: _templates,
        customer: c.json,
        accounts: _jsons,
        amount: data['amount'] as String,
        mode: data['mode'] as String,
        date: DateTime.parse(data['received_on'] as String),
        liya: online ? 'Online' : _liya(),
        hisaab: Hisaab.bits(parts, extra, labels).join('\n'), // har khata alag line
      );
      link = MessageText.link(c.messageChannel, c.mobile, text);
    }
    Get.offNamed(Routes.receipt, arguments: {
      'name': c.name,
      'code': c.qrCode,
      'amount': data['amount'],
      'mode': data['mode'],
      'liya': online ? 'Online' : _liya(),
      'paid_by': data['paid_by_name'],
      'date': data['received_on'],
      'receipt_no': _receiptNo,
      'allocation_text': allocation,
      'split': split,
      'baaki': Fmt.paiseToText(baaki),
      'synced': server != null,
      'link': link,
      'channel': c.messageChannel,
    });
    if (link != null) _open(link);
  }

  Future<void> _open(String link) async {
    try {
      if (!await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication)) toast(S.cantOpen);
    } catch (_) {
      toast(S.cantOpen);
    }
  }

  void _fail(String message) {
    error.value = message;
    saving.value = false;
  }

  @override
  void onClose() {
    for (final c in [amount, reason, note]) {
      c.dispose();
    }
    super.onClose();
  }
}
