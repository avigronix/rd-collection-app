import 'package:get/get.dart';

import '../../core/server_pager.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../widgets/states.dart';

/// Admin: customers ki shikayat — "Jawab baaki" / "Jawab diya". Jawab do => resolved.
class ComplaintsController extends GetxController {
  final status = 'open'.obs;
  late final list = ServerPager((page) => _api.getComplaints(page: page, status: status.value));
  final busy = false.obs;

  ApiService get _api => Get.find<ApiService>();

  @override
  void onInit() {
    super.onInit();
    list.load();
  }

  void setStatus(String s) {
    status.value = s;
    list.loading.value = true;
    list.load();
  }

  Future<void> reply(Map<String, dynamic> c, String text) async {
    if (busy.value) return;
    busy.value = true;
    try {
      await _api.resolveComplaint(c['id'] as int, text);
      await list.load();
    } on AppError catch (e) {
      toast(e.message);
    } finally {
      busy.value = false;
    }
  }
}
