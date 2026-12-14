import 'package:get/get.dart';

import '../../core/routes.dart';
import '../../core/server_pager.dart';
import '../../services/api_service.dart';

/// Alerts: flag wali entries (advance limit se aage, band account, phone ka time, purana phone, doosre ka customer ...).
class AlertsController extends GetxController {
  late final list = ServerPager((page) => Get.find<ApiService>().alerts(page: page));

  @override
  void onInit() {
    super.onInit();
    list.load();
  }

  void openCustomer(int? id) => id == null ? null : Get.toNamed(Routes.customer(id));
}
