import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../widgets/states.dart';

/// Admin Settings: UPI ID, payee naam, statement password, Sunday chhodo, dava alert din, chhoot din,
/// phone time alert, message templates. Har badlav turant server par (sirf wahi field). Net chahiye.
class SettingsController extends GetxController {
  final data = Rxn<Map<String, dynamic>>();
  final error = ''.obs;
  final saving = false.obs;

  ApiService get _api => Get.find<ApiService>();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    error.value = '';
    try {
      data.value = await _api.getSettings();
    } on AppError catch (e) {
      error.value = e.message;
    }
  }

  List<Map<String, dynamic>> get templates =>
      ((data.value?['templates'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  /// Ek ya zyada field badlo, jaise {'skip_sundays': true} ya {'templates': {'reminder': null}}.
  Future<bool> save(Map<String, dynamic> changes) async {
    if (saving.value) return false;
    saving.value = true;
    try {
      data.value = await _api.saveSettings(changes);
      toast(S.saved);
      return true;
    } on AppError catch (e) {
      toast(e.message);
      return false;
    } finally {
      saving.value = false;
    }
  }
}
