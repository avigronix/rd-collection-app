import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/brand_logo.dart';
import '../../widgets/pin_pad.dart';
import 'pin_controller.dart';

class PinView extends GetView<PinController> {
  const PinView({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Obx(() => Column(mainAxisSize: MainAxisSize.min, children: [
                  const BrandLogo(size: 64),
                  const SizedBox(height: 16),
                  Text(controller.title, style: Theme.of(context).textTheme.headlineSmall),
                  if (controller.info.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Text(controller.info, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted)),
                  ],
                  SizedBox(
                    height: 40,
                    child: Center(
                      child: controller.busy.value
                          ? const CircularProgressIndicator.adaptive()
                          : Text(controller.error.value,
                              key: const ValueKey('pin-error'),
                              textAlign: TextAlign.center,
                              style: const TextStyle(color: AppColors.dangerText, fontWeight: FontWeight.w500)),
                    ),
                  ),
                  PinPad(
                    length: controller.entered.value.length,
                    onDigit: controller.digit,
                    onBack: controller.back,
                    enabled: !controller.busy.value,
                  ),
                  if (controller.mode.value == 'unlock')
                    TextButton(onPressed: controller.forgot, child: const Text(S.forgotPin)),
                ])),
          ),
        ),
      ),
    );
  }
}
