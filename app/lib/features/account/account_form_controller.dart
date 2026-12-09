import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../models/rd_account.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// Naya RD account / badlo (admin, net chahiye). QR code server banata hai.
class AccountFormController extends GetxController {
  final int? id = int.tryParse(Get.parameters['id'] ?? '');
  int? customerId = int.tryParse(Get.parameters['customer_id'] ?? '');
  bool get isEdit => id != null;

  final monthly = TextEditingController();
  final daily = TextEditingController();
  final poNo = TextEditingController();
  final aslaas = TextEditingController();
  final postOffice = TextEditingController();
  final oldInst = TextEditingController();
  final oldAccount = false.obs; // "Purana khata hai?" — naye khate me kisht pehle jama hamesha 0
  final oldCount = 0.obs; // oldInst ki ginti (entry kab se shuru hogi, dikhane ke liye)
  final reason = TextEditingController();

  final opening = Fmt.todayIndia().obs;
  final maturity = Rxn<DateTime>();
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
    postOffice.text = a.postOfficeName ?? '';
    oldAccount.value = a.oldInstallments > 0;
    oldInst.text = a.oldInstallments > 0 ? '${a.oldInstallments}' : '';
    opening.value = DateTime.parse(a.openingDate);
    maturity.value = a.maturityDate == null ? null : DateTime.parse(a.maturityDate!);
    // defaulted hisaab se aata hai; save hua status "active" hi hai
    status.value = a.status == 'defaulted' ? 'active' : a.status;
    _savedStatus = status.value;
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
    'post_office_name': _text(postOffice),
    'old_installments': oldAccount.value ? (int.tryParse(oldInst.text.trim()) ?? 0) : 0,
    if (isEdit && status.value != _savedStatus) 'status': status.value,
    if (isEdit) 'reason': _text(reason),
  };

  Future<void> save() async {
    if (saving.value || !_validate()) return;
    saving.value = true;
    error.value = '';
    try {
      final saved = isEdit ? await _api.updateAccount(id!, body) : await _api.createAccount(body);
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

  @override
  void onClose() {
    for (final c in [monthly, daily, poNo, aslaas, postOffice, oldInst, reason]) {
      c.dispose();
    }
    super.onClose();
  }
}
