import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../models/customer.dart';
import '../../services/aadhaar_scan_service.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/local_db.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// Naya customer / customer badlo. Admin: sab (net chahiye). Collector: sirf naya customer (apna hi) —
/// net na ho to phone me banta hai (id minus me, client_id se pehchaan) aur sync par server par jata hai.
/// Mobile zaroori nahi (baad me daal sakte hain; QR mobile se banta hai). Aadhaar scan se naam + aakhri 4.
class CustomerFormController extends GetxController {
  final int? id = int.tryParse(Get.parameters['id'] ?? '');
  bool get isEdit => id != null;

  final name = TextEditingController();
  final mobile = TextEditingController();
  final address = TextEditingController();
  final aadhaar4 = TextEditingController();
  final sbNo = TextEditingController();
  final notes = TextEditingController();

  final collectorId = Rxn<int>();
  final channel = 'whatsapp'.obs;
  final passbookWith = Rxn<String>();
  final sbStatus = Rxn<String>();
  final sbPassbookWith = Rxn<String>();
  final dob = Rxn<DateTime>(); // janm tithi (Aadhaar scan se ya khud chuno)

  final collectors = <Map<String, dynamic>>[].obs;
  final ready = false.obs;
  final saving = false.obs;
  final scanning = false.obs;
  final error = ''.obs;
  final scanNote = ''.obs; // scan ke baad: kya bhara / kya nahi mila
  final fieldErrors = <String, String>{}.obs;

  ApiService get _api => Get.find<ApiService>();
  LocalDb get _db => Get.find<LocalDb>();
  bool get isAdmin => Get.find<AuthService>().user.value?.isAdmin ?? false;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    error.value = '';
    if (!isAdmin) {
      ready.value = true; // collector: customer apne aap usi ka
      return;
    }
    try {
      final page = await _api.getUsers(role: 'collector');
      collectors.assignAll((page['items'] as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .where((u) => u['active'] == true));
      if (isEdit && !ready.value) _fill(Customer.fromJson(await _api.getCustomer(id!)));
      ready.value = true;
    } on AppError catch (e) {
      error.value = e.message;
    }
  }

  void _fill(Customer c) {
    name.text = c.name;
    mobile.text = c.mobile;
    dob.value = c.dob == null ? null : DateTime.tryParse(c.dob!);
    address.text = c.address ?? '';
    aadhaar4.text = c.aadhaarLast4 ?? '';
    sbNo.text = c.sbAccountNo ?? '';
    notes.text = c.notes ?? '';
    collectorId.value = c.collectorId;
    channel.value = c.messageChannel;
    passbookWith.value = c.rdPassbookWith;
    sbStatus.value = c.sbStatus;
    sbPassbookWith.value = c.sbPassbookWith;
    // purani value list me na ho (vasuli wala hat gaya) => dropdown na toote
    if (c.collectorId != null && !collectors.any((u) => u['id'] == c.collectorId)) {
      collectors.add({'id': c.collectorId, 'name': c.collectorName ?? '#${c.collectorId}'});
    }
  }

  /// Camera => naam + aakhri 4 bharo (user badal sakta hai). Photo kahin save nahi.
  Future<void> scanAadhaar() async {
    if (scanning.value) return;
    scanning.value = true;
    scanNote.value = '';
    try {
      final r = await AadhaarScanService.scan();
      if (r == null) return; // camera band kiya
      if (r.isEmpty) {
        scanNote.value = S.aadhaarScanFailed;
        return;
      }
      if (r.name != null) name.text = r.name!;
      if (r.last4 != null) aadhaar4.text = r.last4!;
      final d = parseDob(r.dob);
      if (d != null) dob.value = d;
      scanNote.value = [
        r.isComplete ? S.aadhaarScanDone : S.aadhaarScanPartial,
        if (r.dob != null && d == null) S.dobYearOnly(r.dob!),
      ].join('\n');
    } on AppError catch (e) {
      scanNote.value = e.message;
    } catch (_) {
      scanNote.value = S.aadhaarScanFailed;
    } finally {
      scanning.value = false;
    }
  }

  /// Aadhaar ki "12/05/1985" => DateTime. Sirf saal ("1990") ho to null (khud chunna padega).
  static DateTime? parseDob(String? text) {
    final m = RegExp(r'^(\d{2})[/-](\d{2})[/-](\d{4})$').firstMatch(text ?? '');
    if (m == null) return null;
    final d = DateTime(int.parse(m[3]!), int.parse(m[2]!), int.parse(m[1]!));
    return d.day == int.parse(m[1]!) && d.month == int.parse(m[2]!) ? d : null; // 31/02 jaisi galat tareekh nahi
  }

  bool _validate() {
    final errs = <String, String>{};
    if (name.text.trim().length < 2) errs['name'] = S.nameShort;
    final m = mobile.text.trim();
    if (m.isNotEmpty && !RegExp(r'^\d{10}$').hasMatch(m)) errs['mobile'] = S.mobileWrong;
    final a4 = aadhaar4.text.trim();
    if (a4.isNotEmpty && !RegExp(r'^\d{4}$').hasMatch(a4)) errs['aadhaar'] = S.aadhaarWrong;
    fieldErrors.assignAll(errs);
    return errs.isEmpty;
  }

  static String? _text(TextEditingController c) => c.text.trim().isEmpty ? null : c.text.trim();

  Map<String, dynamic> get body => {
        'name': name.text.trim(),
        'mobile': _text(mobile),
        'dob': dob.value == null ? null : Fmt.apiDate(dob.value!),
        'address': _text(address),
        'aadhaar_last4': _text(aadhaar4),
        if (isAdmin) 'collector_id': collectorId.value,
        'message_channel': channel.value,
        'rd_passbook_with': passbookWith.value,
        'sb_status': sbStatus.value,
        'sb_account_no': sbStatus.value == S.hai ? _text(sbNo) : null,
        'sb_passbook_with': sbStatus.value == S.hai ? sbPassbookWith.value : null,
        'notes': _text(notes),
      };

  Future<void> save() async {
    if (saving.value || !_validate()) return;
    saving.value = true;
    error.value = '';
    try {
      final Map<String, dynamic> saved;
      try {
        saved = isEdit ? await _api.updateCustomer(id!, body) : await _api.createCustomer(body);
      } on AppError catch (e) {
        if (!e.isOffline || isEdit) rethrow;
        return await _saveOffline();
      }
      await Get.find<SyncService>().saveCustomer(saved);
      Get.find<SyncService>().changed.value++;
      toast(S.customerSaved);
      if (isEdit) {
        Get.back(result: true);
      } else {
        Get.offNamed(Routes.customer(saved['id'] as int));
      }
    } on AppError catch (e) {
      error.value = e.message;
    } finally {
      saving.value = false;
    }
  }

  /// Bina net: phone me customer (id minus me) + outbox 'customer'. Same client_id => server par ek hi.
  Future<void> _saveOffline() async {
    final clientId = const Uuid().v4();
    final localId = -DateTime.now().millisecondsSinceEpoch ~/ 1000;
    final me = Get.find<AuthService>().user.value;
    await _db.outboxAdd(clientId, 'customer', {...body, 'accounts': <Object>[]});
    await _db.insert('customers', Customer({
      ...body,
      'id': localId,
      'client_id': clientId,
      'collector_id': me?.id,
      'collector_name': me?.name,
      'active': true,
    }).toDb());
    final sync = Get.find<SyncService>();
    await sync.refreshPending();
    sync.changed.value++;
    toast(S.savedOnPhone);
    Get.offNamed(Routes.customer(localId));
  }

  @override
  void onClose() {
    for (final c in [name, mobile, address, aadhaar4, sbNo, notes]) {
      c.dispose();
    }
    super.onClose();
  }
}
