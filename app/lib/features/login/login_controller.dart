import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';

/// Login screen: admin/vasuli wala = mobile + password, customer = mobile + PIN.
class LoginController extends GetxController {
  final mobile = TextEditingController();
  final secret = TextEditingController(); // password ya PIN
  final isCustomer = false.obs;
  final hideSecret = true.obs;
  final loading = false.obs;
  final error = ''.obs;
  final canSubmit = false.obs;

  AuthService get _auth => Get.find<AuthService>();

  @override
  void onInit() {
    super.onInit();
    mobile.addListener(_check);
    secret.addListener(_check);
  }

  void _check() {
    final m = mobile.text.trim();
    final s = secret.text;
    canSubmit.value = RegExp(r'^\d{10}$').hasMatch(m) &&
        (isCustomer.value ? RegExp(r'^\d{4}$').hasMatch(s) : s.isNotEmpty);
  }

  void toggleCustomer() {
    isCustomer.toggle();
    secret.clear();
    error.value = '';
    _check();
  }

  Future<void> submit() async {
    if (!canSubmit.value || loading.value) return;
    loading.value = true;
    error.value = '';
    try {
      await _auth.login(
        mobile: mobile.text.trim(),
        password: isCustomer.value ? null : secret.text,
        pin: isCustomer.value ? secret.text : null,
      );
      Get.offAllNamed(await _auth.nextRoute());
    } on AppError catch (e) {
      error.value = e.message;
    } catch (_) {
      error.value = S.somethingWrong;
    } finally {
      loading.value = false;
    }
  }

  @override
  void onClose() {
    mobile.dispose();
    secret.dispose();
    super.onClose();
  }
}
