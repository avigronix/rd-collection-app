import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';

/// Admin ne password reset kiya => pehle naya password (purane sab login band ho chuke).
class ChangePasswordController extends GetxController {
  final oldPassword = TextEditingController();
  final newPassword = TextEditingController();
  final again = TextEditingController();
  final loading = false.obs;
  final error = ''.obs;

  Future<void> submit() async {
    if (loading.value) return;
    if (newPassword.text.length < 6) {
      error.value = S.passwordShort;
      return;
    }
    if (newPassword.text != again.text) {
      error.value = S.passwordsNotSame;
      return;
    }
    loading.value = true;
    error.value = '';
    try {
      final auth = Get.find<AuthService>();
      await auth.changePassword(oldPassword.text, newPassword.text);
      Get.offAllNamed(await auth.nextRoute());
    } on AppError catch (e) {
      error.value = e.message;
    } finally {
      loading.value = false;
    }
  }

  @override
  void onClose() {
    oldPassword.dispose();
    newPassword.dispose();
    again.dispose();
    super.onClose();
  }
}
