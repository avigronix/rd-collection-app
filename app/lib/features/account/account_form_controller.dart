import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../../core/formatters.dart';
import '../../core/hisaab.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../models/customer.dart';
import '../../models/rd_account.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/local_db.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// Naya RD account / badlo. Admin: sab (net chahiye). Collector: apne customer ka naya khata — net na ho to phone
/// me banta hai (outbox 'account', sync par server par). QR customer ka hota hai (mobile se, server banata hai).
/// Maturity: khulne ki date chunte hi +5 saal (badal sakte hain). Purana khata: PO me kitni kisht + is mahine ka ₹.
class AccountFormController extends GetxController {
  final int? id = int.tryParse(Get.parameters['id'] ?? '');
  int? customerId = int.tryParse(Get.parameters['customer_id'] ?? '');
  bool get isEdit => id != null;

  final monthly = TextEditingController();
  final daily = TextEditingController();
  final poNo = TextEditingController();
  final aslaas = TextEditingController();
  final holder = TextEditingController(); // khata-dharak (PO me jiske naam), customer se alag ho tab
  final postOffice = TextEditingController();
  final oldInst = TextEditingController();
  final oldAccount = false.obs; // "Purana khata hai?" — naye khate me kisht pehle jama hamesha 0
  final oldCount = 0.obs; // oldInst ki ginti (entry kab se shuru hogi, dikhane ke liye)
  final reason = TextEditingController();
  final openingJama = TextEditingController(); // purana khata: is mahine ab tak ₹

  final opening = Fmt.todayIndia().obs;
  final maturity = Rxn<DateTime>(_plus5(Fmt.todayIndia()));
  final status = 'active'.obs;
  String _savedStatus = 'active';

  final ready = false.obs;
  final saving = false.obs;
  final error = ''.obs;
  final warning = ''.obs; // "mahina poora nahi hoga" — sirf chetavni
  final fieldErrors = <String, String>{}.obs;

  ApiService get _api => Get.find<ApiService>();

  @override
  void onInit() {
    super.onInit();
    monthly.addListener(_checkAmounts);
    daily.addListener(_checkAmounts);
    oldInst.addListener(() => oldCount.value = int.tryParse(oldInst.text.trim()) ?? 0);
    load();
  }

  Future<void> load() async {
    if (!isEdit) {
      ready.value = true;
      return;
    }
    error.value = '';
    try {
      _fill(RdAccount.fromJson(await _api.getAccount(id!)));
      ready.value = true;
    } on AppError catch (e) {
      error.value = e.message;
    }
  }

  void _fill(RdAccount a) {
    customerId = a.customerId;
    monthly.text = _plain(a.monthly);
    daily.text = _plain(a.daily);
    poNo.text = a.poAccountNo ?? '';
    aslaas.text = a.aslaasNo ?? '';
    holder.text = a.holderName ?? '';
    postOffice.text = a.postOfficeName ?? '';
    oldAccount.value = a.oldInstallments > 0;
    oldInst.text = a.oldInstallments > 0 ? '${a.oldInstallments}' : '';
    opening.value = DateTime.parse(a.openingDate);
    maturity.value = a.maturityDate == null ? null : DateTime.parse(a.maturityDate!);
    // defaulted hisaab se aata hai; save hua status "active" hi hai
    status.value = a.status == 'defaulted' ? 'active' : a.status;
    _savedStatus = status.value;
  }

  static DateTime _plus5(DateTime d) => DateTime(d.year + 5, d.month, d.day);

  /// Khulne ki date badli => maturity +5 saal apne aap (admin baad me badal sakta hai).
  void setOpening(DateTime d) {
    opening.value = d;
    maturity.value = _plus5(d);
  }

  /// Purane khate me entry kis din se: khulne ke mahine ki 1 tarikh + jama kisht ke mahine.
  DateTime get entryFrom {
    final o = opening.value;
    return oldAccount.value && oldCount.value > 0 ? DateTime(o.year, o.month + oldCount.value) : o;
  }

  /// "3000.00" => "3000", "50.50" rehne do.
  static String _plain(String v) => v.endsWith('.00') ? v.substring(0, v.length - 3) : v;

  void _checkAmounts() {
    final m = Fmt.toPaise(monthly.text), d = Fmt.toPaise(daily.text);
    warning.value = (m != null && d != null && d > 0 && d <= m && d * 30 < m) ? S.monthNotFull : '';
  }

  bool _validate() {
    final errs = <String, String>{};
    final m = Fmt.toPaise(monthly.text), d = Fmt.toPaise(daily.text);
    if (m == null || m <= 0) errs['monthly'] = S.amountWrong;
    if (d == null || d <= 0) errs['daily'] = S.amountWrong;
    if (m != null && d != null && d > m) errs['daily'] = S.dailyMoreThanMonthly;
    if (poNo.text.trim().isNotEmpty && !RegExp(r'^\d{12}$').hasMatch(poNo.text.trim())) errs['po'] = S.poNoWrong;
    final oj = openingJama.text.trim();
    if (oj.isNotEmpty && (Fmt.toPaise(oj) == null || Fmt.toPaise(oj)! < 0)) errs['opening_jama'] = S.amountWrong;
    if (oldAccount.value) {
      final old = int.tryParse(oldInst.text.trim());
      if (old == null || old < 1) {
        errs['old'] = S.oldMissing;
      } else if (old > 59) {
        errs['old'] = S.oldWrong;
      }
    }
    fieldErrors.assignAll(errs);
    return errs.isEmpty;
  }

  static String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Map<String, dynamic> get body => {
    if (!isEdit) 'customer_id': customerId,
    'monthly_amount': Fmt.paiseToText(Fmt.toPaise(monthly.text)!),
    'daily_amount': Fmt.paiseToText(Fmt.toPaise(daily.text)!),
    'opening_date': Fmt.apiDate(opening.value),
    if (maturity.value != null) 'maturity_date': Fmt.apiDate(maturity.value!),
    'po_account_no': _text(poNo),
    'aslaas_no': _text(aslaas),
    'holder_name': _text(holder),
    'post_office_name': _text(postOffice),
    'old_installments': oldAccount.value ? (int.tryParse(oldInst.text.trim()) ?? 0) : 0,
    if (!isEdit && oldAccount.value && (Fmt.toPaise(openingJama.text) ?? 0) > 0)
      'opening_jama': Fmt.paiseToText(Fmt.toPaise(openingJama.text)!),
    if (isEdit && status.value != _savedStatus) 'status': status.value,
    if (isEdit) 'reason': _text(reason),
  };

  Future<void> save() async {
    if (saving.value || !_validate()) return;
    saving.value = true;
    error.value = '';
    try {
      final Map<String, dynamic> saved;
      try {
        if (!isEdit && (customerId ?? 0) < 0) throw const AppError(''); // customer abhi phone par hi hai
        saved = isEdit ? await _api.updateAccount(id!, body) : await _api.createAccount(body);
      } on AppError catch (e) {
        if (!e.isOffline || isEdit) rethrow;
        return await _saveOffline();
      }
      await Get.find<SyncService>().saveAccount(saved);
      Get.find<SyncService>().changed.value++;
      final closed = saved['active'] == false;
      toast(closed ? S.accountClosedGone : S.accountSaved);
      Get.back(result: closed ? 'closed' : true);
    } on AppError catch (e) {
      error.value = e.message;
    } finally {
      saving.value = false;
    }
  }

  /// Bina net: phone me khata (id minus me, hisaab phone karega) + outbox 'account'. Sync par server banata hai.
  Future<void> _saveOffline() async {
    final db = Get.find<LocalDb>();
    final rows = await db.query('customers', where: 'id = ?', args: [customerId]);
    if (rows.isEmpty) return;
    final c = Customer.fromDb(rows.first);
    final clientId = const Uuid().v4();
    final data = {...body}..remove('customer_id');
    await db.outboxAdd(clientId, 'account', {
      ...data,
      if (c.localOnly) 'customer_client_id': c.clientId else 'customer_id': c.id,
    });
    final count = (await db.query('rd_accounts', where: 'customer_id = ?', args: [c.id])).length;
    final o = opening.value;
    final old = data['old_installments'] as int;
    final json = {
      ...data,
      'id': -DateTime.now().millisecondsSinceEpoch ~/ 1000,
      'client_id': clientId,
      'customer_id': c.id,
      'serial_no': count + 1,
      'maturity_date': Fmt.apiDate(maturity.value ?? _plus5(o)),
      'dues_from': Fmt.apiDate(old > 0 ? DateTime(o.year, o.month + old) : o),
      'status': 'active',
      'active': true,
      'jama_app': '0.00',
    };
    final skip = await db.getMeta('skip_sundays') == 'true';
    final first = Hisaab.summary(json, Hisaab.fill(Hisaab.slots([json], skipSundays: skip),
        Fmt.toPaise('${data['opening_jama'] ?? 0}') ?? 0), Fmt.todayIndia(), skipSundays: skip);
    await db.insert('rd_accounts', RdAccount.fromJson(first).toDb());
    final sync = Get.find<SyncService>();
    await sync.refreshPending();
    sync.changed.value++;
    toast(S.savedOnPhone);
    Get.back(result: true);
  }

  @override
  void onClose() {
    for (final c in [monthly, daily, poNo, aslaas, holder, postOffice, oldInst, reason, openingJama]) {
      c.dispose();
    }
    super.onClose();
  }
}
