import 'package:get/get.dart';

import '../../core/routes.dart';
import '../../core/server_pager.dart';
import '../../services/api_service.dart';

/// Alerts: (1) flag wali entries; (2) online dave jo statement me nahi mile. Pehle: (advance limit se aage, band account, phone ka time, purana phone, doosre ka customer ...).
class AlertsController extends GetxController {
  late final list = ServerPager((page) => Get.find<ApiService>().alerts(page: page));

  /// Collector ke "Online diya" dave jo 2 din baad bhi statement me poore nahi mile.
  late final claims = ServerPager(
      (page) => Get.find<ApiService>().getVisits(page: page, result: 'online', claimStatus: 'not_found'));

  @override
  void onInit() {
    super.onInit();
    list.load();
    claims.load();
  }

  void openCustomer(int? id) => id == null ? null : Get.toNamed(Routes.customer(id));
}
