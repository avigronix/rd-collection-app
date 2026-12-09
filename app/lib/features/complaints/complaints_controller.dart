import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/server_pager.dart';
import '../../core/strings.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../widgets/states.dart';

/// Admin: customers ki shikayat — "Jawab baaki" / "Jawab diya". Jawab do => resolved + WhatsApp/SMS khulta hai.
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
      final r = await _api.resolveComplaint(c['id'] as int, text);
      await list.load();
      await sendReply(r);
    } on AppError catch (e) {
      toast(e.message);
    } finally {
      busy.value = false;
    }
  }

  /// Jawab customer ko WhatsApp / SMS par (app me to dikhta hi hai).
  Future<void> sendReply(Map<String, dynamic> c) async {
    final link = c['reply_link'] as String?;
    if (link == null) return;
    try {
      if (!await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication)) toast(S.cantOpen);
    } catch (_) {
      toast(S.cantOpen);
    }
  }
}
