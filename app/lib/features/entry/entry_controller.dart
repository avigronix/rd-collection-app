import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:uuid/uuid.dart';

import '../../core/allocation_preview.dart';
import '../../core/formatters.dart';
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
import '../../services/location_service.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// Nayi entry (admin + vasuli wala).
/// Net hai => seedha server (saare niyam, pakka hisaab). Net nahi / server band => phone me save + outbox
/// (same client_id, isliye kabhi do baar nahi judegi) aur hisaab ka andaza. Dono me raseed turant.
class EntryController extends GetxController {
  final int accountId = int.parse(Get.parameters['account_id'] ?? '0');

  final account = Rxn<RdAccount>();
  final customer = Rxn<Customer>();
  final collectors = <Map<String, dynamic>>[].obs;

  final amount = TextEditingController();
  final reason = TextEditingController();
  final note = TextEditingController();
  final mode = 'cash'.obs; // cash | online (vasuli wala: sirf cash)
  final collectedBy = Rxn<int>(); // null = khud
  final receivedOn = Fmt.todayIndia().obs;
  final period = 'auto'.obs; // auto | dates | full_month | month
  final dates = <DateTime>{}.obs;
  final datesMonth = Fmt.todayIndia().obs; // "Date chuno" me kaunsa mahina dikh raha
  final pickedMonth = Rxn<DateTime>();

  final preview = ''.obs;
  final previewError = ''.obs;
  final previewOffline = false.obs;
  final needsConfirm = false.obs;
  String extraText = '';
  PreviewResult? _local; // bina net ka andaza
  final saving = false.obs;
  final error = ''.obs;

  // ek screen = ek entry: retry par wahi client_id + raseed no. (server do baar nahi jodega)
  final String clientId = const Uuid().v4();
  String? _receiptNo;
  Future<({String lat, String lng})?>? _gps;
  final _tick = 0.obs;

  ApiService get _api => Get.find<ApiService>();
  LocalDb get _db => Get.find<LocalDb>();
  AuthService get _auth => Get.find<AuthService>();
  bool get isAdmin => _auth.user.value?.isAdmin ?? false;
  bool get isToday => receivedOn.value == Fmt.todayIndia();
  int? get amountPaise {
    final p = Fmt.toPaise(amount.text);
    return p == null || p <= 0 ? null : p;
  }

  /// Band account: vasuli wala entry nahi kar sakta; admin wajah ke saath.
  bool get blocked => (account.value?.isBand ?? false) && !isAdmin;
  bool get needReason => (account.value?.isBand ?? false) && isAdmin;

  @override
  void onInit() {
    super.onInit();
    _gps = LocationService.getFix(); // GPS pehle se (5 sec); save ko rukna na pade
    amount.addListener(changed);
    debounce(_tick, (_) => refreshPreview(), time: const Duration(milliseconds: 400));
    load();
  }

  Future<void> load() async {
    final rows = await _db.query('rd_accounts', where: 'id = ?', args: [accountId]);
    if (rows.isEmpty) {
      error.value = S.notFound;
      return;
    }
    account.value = RdAccount.fromDb(rows.first);
    final c = await _db.query('customers', where: 'id = ?', args: [account.value!.customerId]);
    if (c.isNotEmpty) customer.value = Customer.fromDb(c.first);
    final t = await _db.getMeta('templates');
    if (t != null) _templates = Map<String, String>.from(jsonDecode(t) as Map);
    if (isAdmin) await _loadCollectors();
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

  /// Kuch bhi badla => 400 ms baad hisaab dobara.
  void changed() {
    needsConfirm.value = false;
    _tick.value++;
  }

  void setMode(String m) {
    mode.value = m;
    changed();
  }

  void setPeriod(String p) {
    period.value = p;
    if (p == 'full_month') pickedMonth.value = DateTime(receivedOn.value.year, receivedOn.value.month);
    changed();
  }

  void toggleDate(DateTime d) {
    dates.contains(d) ? dates.remove(d) : dates.add(d);
    changed();
  }

  /// "1 tarikh se aaj tak": dikh rahe mahine ke saare chalne wale din (khulne ke baad, aaj tak) chuno.
  void pickUpToToday() {
    final m = datesMonth.value, today = Fmt.todayIndia();
    final from = DateTime.parse(account.value!.duesFrom);
    for (var d = DateTime(m.year, m.month, 1); d.month == m.month && !d.isAfter(today); d = DateTime(d.year, d.month, d.day + 1)) {
      if (!d.isBefore(from)) dates.add(d);
    }
    changed();
  }

  void clearDates() {
    dates.clear();
    changed();
  }

  void moveDatesMonth(int delta) =>
      datesMonth.value = DateTime(datesMonth.value.year, datesMonth.value.month + delta);

  /// Server ko jaane wala data (POST /api/payments jaisa).
  Map<String, dynamic> body({bool confirmExtra = false}) {
    final m = period.value == 'month' || period.value == 'full_month' ? pickedMonth.value : null;
    return {
      'client_id': clientId,
      'rd_account_id': accountId,
      'amount': Fmt.paiseToText(amountPaise ?? 0),
      'mode': isAdmin ? mode.value : 'cash',
      'received_on': Fmt.apiDate(receivedOn.value),
      'period_mode': switch (period.value) { 'dates' => 'dates', 'month' || 'full_month' => 'month', _ => 'auto' },
      if (period.value == 'dates') 'dates': (dates.toList()..sort()).map(Fmt.apiDate).toList(),
      if (m != null) 'month': Fmt.apiMonth(m),
      if (isAdmin && mode.value == 'cash' && collectedBy.value != null) 'collected_by': collectedBy.value,
      'confirm_extra': confirmExtra,
      if (needReason && reason.text.trim().isNotEmpty) 'reason': reason.text.trim(),
      if (note.text.trim().isNotEmpty) 'note': note.text.trim(),
    };
  }

  // ---------------------------------------------------------------- hisaab (preview)

  /// Hisaab dobara (server ya bina net andaza). changed() ise 400 ms baad bulata hai.
  Future<void> refreshPreview() async {
    final tick = _tick.value;
    final amt = amountPaise;
    previewError.value = '';
    _local = null;
    if (amt == null || account.value == null || blocked) {
      preview.value = '';
      return;
    }
    try {
      final r = await _api.previewPayment(body());
      if (tick != _tick.value) return;
      previewOffline.value = false;
      preview.value = r['allocation_text'] as String? ?? '';
      needsConfirm.value = r['needs_confirm'] == true;
      extraText = r['extra_text'] as String? ?? '';
    } on AppError catch (e) {
      if (tick != _tick.value) return;
      if (!e.isOffline) {
        preview.value = '';
        previewError.value = e.message;
        return;
      }
      previewOffline.value = true;
      await _localPreview(amt);
    }
  }

  /// Bina net: sirf "aaj ke hisaab" (auto + aaj ki date) ka andaza; baaki server sync par.
  Future<void> _localPreview(int amt) async {
    if (period.value != 'auto' || !isToday) {
      preview.value = S.previewLater;
      return;
    }
    final skip = await _db.getMeta('skip_sundays') == 'true';
    final r = AllocationPreview.run(account.value!.json, amt, Fmt.todayIndia(), skipSundays: skip);
    _local = r;
    if (r.allPaid) {
      previewError.value = S.kishtPoori;
    } else if (r.overLimit > 0) {
      previewError.value = S.overLimit(Fmt.rupees(Fmt.paiseToText(r.overLimit)), Fmt.date(r.limit));
    }
    preview.value = AllocationPreview.text(amt, r);
  }

  // ---------------------------------------------------------------- save

  Future<void> save({required bool send, bool confirmExtra = false}) async {
    if (saving.value || blocked) return;
    error.value = '';
    final amt = amountPaise;
    if (amt == null) return _fail(S.enterAmount);
    if (period.value == 'dates' && dates.isEmpty) return _fail(S.pickDates);
    if ((period.value == 'month') && pickedMonth.value == null) return _fail(S.pickMonthLabel);
    if (needReason && reason.text.trim().length < 3) return _fail(S.reasonNeeded);
    if (!confirmExtra && needsConfirm.value && !previewOffline.value) {
      if (!await _confirm(extraText)) return;
      confirmExtra = true;
    }
    if (previewOffline.value && _local != null && (_local!.overLimit > 0 || _local!.allPaid)) {
      if (!await _confirm(S.overLimitConfirm)) return;
    }

    saving.value = true;
    try {
      _receiptNo ??= await _nextReceiptNo();
      final fix = await _gps;
      final data = {
        ...body(confirmExtra: confirmExtra),
        'receipt_no': _receiptNo,
        'device_time': DateTime.now().toUtc().toIso8601String(),
        if (fix != null) 'lat': fix.lat,
        if (fix != null) 'lng': fix.lng,
        'message_sent': send,
      };
      Map<String, dynamic>? server;
      try {
        server = await _api.createPayment(data);
      } on AppError catch (e) {
        if (e.status == 409) {
          // zyada paisa: admin "Theek hai" bole to dobara (same client_id)
          saving.value = false;
          if (await _confirm(e.message)) await save(send: send, confirmExtra: true);
          return;
        }
        if (!e.isOffline) return _fail(e.message);
      }
      final synced = server != null;
      synced ? await _savedOnServer(server) : await _savedOffline(data, amt);
      HapticFeedback.mediumImpact();
      final sync = Get.find<SyncService>();
      sync.changed.value++;
      if (!synced) await sync.refreshPending(); // badge: "N sync baaki"
      _showReceipt(server, data, send: send);
    } finally {
      saving.value = false;
    }
  }

  Future<void> _savedOnServer(Map<String, dynamic> server) async {
    await _db.insert('payments', Payment.fromJson(server).toDb());
    try {
      await Get.find<SyncService>().saveAccount(await _api.getAccount(accountId));
    } on AppError {
      // account ka naya hisaab agli sync me
    }
    await _reloadAccount();
  }

  /// Phone me: outbox (server ko jayegi) + entries list ("Sync baaki") + account ka andaza.
  Future<void> _savedOffline(Map<String, dynamic> data, int amt) async {
    await _db.outboxAdd(clientId, 'payment', data);
    final json = {
      ...data,
      'id': null,
      'customer_id': account.value!.customerId,
      'collector_name': data['mode'] == 'online' ? 'Online' : _liya(),
      'edited': false,
      'active': true,
    };
    await _db.insert('payments', Payment(json, synced: false).toDb());
    if (_local == null && period.value == 'auto' && isToday) {
      final skip = await _db.getMeta('skip_sundays') == 'true';
      _local = AllocationPreview.run(account.value!.json, amt, Fmt.todayIndia(), skipSundays: skip);
    }
    if (_local != null) {
      final updated = AllocationPreview.applyTo(account.value!.json, _local!, Fmt.todayIndia());
      await _db.insert('rd_accounts', RdAccount.fromJson(updated).toDb());
      await _reloadAccount();
    }
  }

  Future<void> _reloadAccount() async {
    final rows = await _db.query('rd_accounts', where: 'id = ?', args: [accountId]);
    if (rows.isNotEmpty) account.value = RdAccount.fromDb(rows.first);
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

  void _showReceipt(Map<String, dynamic>? server, Map<String, dynamic> data, {required bool send}) {
    final a = account.value!;
    final c = customer.value!;
    final online = data['mode'] == 'online';
    String? link;
    if (send) {
      final text = MessageText.forPayment(
        templates: _templates,
        customer: c.json,
        account: a.json,
        amount: data['amount'] as String,
        mode: data['mode'] as String,
        date: receivedOn.value,
        liya: online ? 'Online' : _liya(),
      );
      link = MessageText.link(c.messageChannel, c.mobile, text);
    }
    Get.offNamed(Routes.receipt, arguments: {
      'name': c.name,
      'code': a.qrCode,
      'amount': data['amount'],
      'mode': data['mode'],
      'liya': online ? 'Online' : _liya(),
      'date': Fmt.apiDate(receivedOn.value),
      'receipt_no': _receiptNo,
      'allocation_text': server?['allocation_text'] ?? (preview.value == S.previewLater ? '' : preview.value),
      'baaki': a.baaki,
      'synced': server != null,
      'link': link,
      'channel': c.messageChannel,
    });
    if (link != null) _open(link);
  }

  Map<String, String> _templates = const {};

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

  Future<bool> _confirm(String text) => Get.context == null ? Future.value(true) : confirmDialog(Get.context!, text);

  @override
  void onClose() {
    for (final c in [amount, reason, note]) {
      c.dispose();
    }
    super.onClose();
  }
}
