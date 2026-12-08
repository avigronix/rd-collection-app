import 'package:get/get.dart';

import '../../core/routes.dart';
import '../../core/server_pager.dart';
import '../../services/api_service.dart';

/// Ek report ki list: baaki (late / baaki wale), monthly (aaya vs aana tha), growth, audit log.
class ReportListController extends GetxController {
  final String kind = Get.parameters['kind'] ?? 'baaki';
  late final list = ServerPager((page) => Get.find<ApiService>().report(kind, page: page));

  @override
  void onInit() {
    super.onInit();
    list.load();
  }

  void openCustomer(int id) => Get.toNamed(Routes.customer(id));
}
