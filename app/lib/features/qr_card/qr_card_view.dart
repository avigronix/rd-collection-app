import 'package:get/get.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../core/brand.dart';
import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/states.dart';
import 'qr_card_controller.dart';

/// QR card (design 10): brand, QR, naam, code + roz, "message mita na dein". Share = card ki photo.
class QrCardView extends GetView<QrCardController> {
  const QrCardView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.qrTitle)),
        body: Obx(() {
          final qr = controller.qr.value;
          if (qr == null) {
            return controller.error.value.isEmpty
                ? const Center(child: CircularProgressIndicator.adaptive())
                : ErrorState(message: controller.error.value, onRetry: controller.load);
          }
          return ListView(padding: const EdgeInsets.all(20), children: [
            Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 360),
                child: RepaintBoundary(key: controller.cardKey, child: _card(qr)),
              ),
            ),
            const SizedBox(height: 12),
            Text('UPI: ${qr['upi_id']} · ${qr['payee_name']}',
                textAlign: TextAlign.center, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            if (controller.canRegenerate) ...[
              const SizedBox(height: 24),
              Center(
                child: TextButton.icon(
                  key: const ValueKey('regen-qr'),
                  style: TextButton.styleFrom(foregroundColor: AppColors.dangerText, minimumSize: const Size(0, 44)),
                  onPressed: controller.regenerating.value
                      ? null
                      : () async {
                          if (await confirmDialog(context, S.qrRegenerateWarn, yes: S.qrRegenerate)) controller.regenerate();
                        },
                  icon: const Icon(Icons.autorenew),
                  label: const Text(S.qrRegenerate),
                ),
              ),
            ],
          ]);
        }),
        bottomNavigationBar: Obx(() => controller.qr.value == null
            ? const SizedBox.shrink()
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: FilledButton.icon(
                    key: const ValueKey('share-qr'),
                    onPressed: controller.sharing.value ? null : controller.share,
                    icon: const Icon(Icons.share),
                    label: const Text(S.share),
                  ),
                ),
              )),
      );

  Widget _card(Map<String, dynamic> qr) {
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(children: [
        Container(
          width: double.infinity,
          decoration: BoxDecoration(gradient: AppDecor.hero().gradient),
          padding: const EdgeInsets.symmetric(vertical: 18, horizontal: 12),
          child: const Column(children: [
            Text(Brand.companyName,
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800)),
            SizedBox(height: 4),
            Text(S.qrScanText, style: TextStyle(color: Color(0xFFBFE6D8), fontSize: 14)),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
          child: Column(children: [
            QrImageView(
              data: qr['upi_link'] as String,
              size: 220,
              backgroundColor: Colors.white,
              padding: EdgeInsets.zero,
            ),
            const SizedBox(height: 18),
            Text(controller.customer.value?.name ?? '',
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.text)),
            const SizedBox(height: 4),
            Text(S.qrCode(qr['code'] as String, controller.dailyTotal.value.isEmpty ? '' : Fmt.rupees(controller.dailyTotal.value)),
                style: const TextStyle(color: AppColors.muted, fontSize: 15)),
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(color: AppColors.cashChip, borderRadius: BorderRadius.circular(14)),
              child: const Text(S.qrNote,
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppColors.cashChipText, fontWeight: FontWeight.w700, fontSize: 13)),
            ),
          ]),
        ),
      ]),
    );
  }
}
