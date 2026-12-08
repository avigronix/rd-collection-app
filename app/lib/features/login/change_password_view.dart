import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/loading_button.dart';
import 'change_password_controller.dart';

class ChangePasswordView extends GetView<ChangePasswordController> {
  const ChangePasswordView({super.key});

  @override
  Widget build(BuildContext context) {
    Widget field(TextEditingController c, String label) => Padding(
          padding: const EdgeInsets.only(bottom: 14),
          child: TextField(controller: c, obscureText: true, decoration: InputDecoration(labelText: label)),
        );
    return Scaffold(
      appBar: AppBar(title: const Text(S.changePasswordTitle)),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text(S.changePasswordInfo, style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 20),
            field(controller.oldPassword, S.oldPassword),
            field(controller.newPassword, S.newPassword),
            field(controller.again, S.newPasswordAgain),
            Obx(() => controller.error.value.isEmpty
                ? const SizedBox(height: 8)
                : Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: Text(controller.error.value, style: const TextStyle(color: AppColors.dangerText)),
                  )),
            Obx(() => LoadingButton(label: S.save, loading: controller.loading.value, onPressed: controller.submit)),
          ]),
        ),
      ),
    );
  }
}
