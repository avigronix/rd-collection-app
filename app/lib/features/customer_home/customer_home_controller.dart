import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../models/rd_account.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../widgets/states.dart';

/// Customer ka ghar: apne RD account (progress, baaki) + meri shikayat. Sab net se (customer ka offline data nahi).
class CustomerHomeController extends GetxController {
  final name = ''.obs;
  final accounts = <RdAccount>[].obs;
  final complaints = <Map<String, dynamic>>[].obs;
  final complaintsMore = false.obs;
  final loading = true.obs;
  final error = ''.obs;
  final sending = false.obs;
  int _page = 1;

  ApiService get _api => Get.find<ApiService>();

  /// Sab account ka jod (upar wale rangeen card ke liye), paise me.
  int get totalJamaPaise => accounts.fold(0, (sum, a) => sum + (Fmt.toPaise(a.totalJama) ?? 0));
  int get baakiPaise => accounts.fold(0, (sum, a) => sum + a.baakiPaise);

  /// Collector ne "Online diya" likha, bank statement abhi nahi aaya (paise me) — andaza dikhane ko.
  final claimPaise = 0.obs;

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    error.value = '';
    try {
      final me = await _api.myInfo();
      name.value = me['name'].toString();
      claimPaise.value = Fmt.toPaise('${me['claims_pending'] ?? 0}') ?? 0;
      accounts.assignAll((me['accounts'] as List).map((e) => RdAccount(Map<String, dynamic>.from(e as Map))));
      await loadComplaints();
    } on AppError catch (e) {
      error.value = e.isOffline ? S.customerNeedsNet : e.message;
    } finally {
      loading.value = false;
    }
  }

  Future<void> loadComplaints({bool more = false}) async {
    _page = more ? _page + 1 : 1;
    final page = await _api.myComplaints(page: _page);
    final list = (page['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    more ? complaints.addAll(list) : complaints.assignAll(list);
    complaintsMore.value = page['has_next'] == true;
  }

  Future<void> open(RdAccount a) => Get.toNamed(Routes.account(a.id))!;

  /// Customer apna login PIN khud badle (purana PIN zaroori). Admin bhi badal sakta hai.
  Future<void> changePin(String oldPin, String pin) async {
    try {
      await Get.find<AuthService>().changePin(oldPin, pin);
      toast(S.pinChanged);
    } on AppError catch (e) {
      toast(e.message);
    }
  }

  Future<void> complain(String text) async {
    if (sending.value) return;
    sending.value = true;
    try {
      await _api.newComplaint(text);
      toast(S.complaintSent);
      await loadComplaints();
    } on AppError catch (e) {
      toast(e.message);
    } finally {
      sending.value = false;
    }
  }
}
