import 'package:get/get.dart';

import '../../core/server_pager.dart';
import '../../core/strings.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../widgets/states.dart';

/// Admin: vasuli wale — naya banao (turant login), block / chalu, password badlo.
/// Phone approval nahi hota; kisi ko rokna ho to Block.
class UsersController extends GetxController {
  late final collectors = ServerPager((page) => _api.getUsers(role: 'collector', page: page, pageSize: 20));
  final busy = false.obs;

  ApiService get _api => Get.find<ApiService>();

  @override
  void onInit() {
    super.onInit();
    collectors.load();
  }

  Future<bool> _act(Future<void> Function() f, String done) async {
    if (busy.value) return false;
    busy.value = true;
    try {
      await f();
      toast(done);
      await collectors.load();
      return true;
    } on AppError catch (e) {
      toast(e.message);
      return false;
    } finally {
      busy.value = false;
    }
  }

  Future<bool> addCollector(String name, String mobile, String password) =>
      _act(() => _api.createCollector(name, mobile, password), S.collectorAdded);

  Future<bool> setBlocked(Map<String, dynamic> u, bool blocked) =>
      _act(() => _api.setUserBlocked(u['id'] as int, blocked), blocked ? S.userBlocked : S.userUnblocked);

  Future<bool> resetPassword(Map<String, dynamic> u, String password) =>
      _act(() => _api.resetPassword(u['id'] as int, password), S.passwordReset);
}
