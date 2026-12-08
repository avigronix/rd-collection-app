import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/brand.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/loading_button.dart';
import 'login_controller.dart';

class LoginView extends GetView<LoginController> {
  const LoginView({super.key});

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 420),
              child: AutofillGroup(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  const Center(child: BrandLogo(size: 84)),
                  const SizedBox(height: 16),
                  Text(Brand.appName, textAlign: TextAlign.center, style: t.headlineSmall),
                  const SizedBox(height: 4),
                  const Text(S.loginSubtitle, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                  const SizedBox(height: 28),
                  TextField(
                    key: const ValueKey('mobile'),
                    controller: controller.mobile,
                    keyboardType: TextInputType.phone,
                    autofillHints: const [AutofillHints.telephoneNumber],
                    inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(10)],
                    decoration: const InputDecoration(
                        labelText: S.mobile, hintText: S.mobileHint, prefixIcon: Icon(Icons.phone_outlined)),
                    textInputAction: TextInputAction.next,
                  ),
                  const SizedBox(height: 14),
                  Obx(() {
                    final customer = controller.isCustomer.value;
                    return TextField(
                      key: const ValueKey('secret'),
                      controller: controller.secret,
                      obscureText: controller.hideSecret.value,
                      keyboardType: customer ? TextInputType.number : TextInputType.visiblePassword,
                      autofillHints: customer ? null : const [AutofillHints.password],
                      inputFormatters:
                          customer ? [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(4)] : null,
                      decoration: InputDecoration(
                        labelText: customer ? S.pin : S.password,
                        prefixIcon: const Icon(Icons.lock_outline),
                        suffixIcon: IconButton(
                          onPressed: controller.hideSecret.toggle,
                          icon: Icon(controller.hideSecret.value ? Icons.visibility_outlined : Icons.visibility_off_outlined),
                        ),
                      ),
                      onSubmitted: (_) => controller.submit(),
                    );
                  }),
                  Obx(() => controller.error.value.isEmpty
                      ? const SizedBox(height: 20)
                      : Padding(
                          padding: const EdgeInsets.symmetric(vertical: 12),
                          child: Text(controller.error.value,
                              key: const ValueKey('login-error'),
                              style: const TextStyle(color: AppColors.dangerText, fontWeight: FontWeight.w500)),
                        )),
                  Obx(() => LoadingButton(
                        label: S.loginButton,
                        loading: controller.loading.value,
                        onPressed: controller.canSubmit.value ? controller.submit : null,
                      )),
                  const SizedBox(height: 12),
                  Obx(() => TextButton(
                        onPressed: controller.toggleCustomer,
                        child: Text(controller.isCustomer.value ? S.loginAsStaff : S.loginAsCustomer),
                      )),
                ]),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
