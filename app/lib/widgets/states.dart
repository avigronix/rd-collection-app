import 'package:get/get.dart';

import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// Khaali list: "Abhi koi ... nahi".
class EmptyState extends StatelessWidget {
  const EmptyState({super.key, required this.text, this.icon = Icons.inbox_outlined});

  final String text;
  final IconData icon;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 84,
              height: 84,
              decoration: BoxDecoration(color: AppColors.brandSoft, shape: BoxShape.circle),
              child: Icon(icon, size: 40, color: Theme.of(context).colorScheme.primary),
            ),
            const SizedBox(height: 14),
            Text(text,
                textAlign: TextAlign.center,
                style: const TextStyle(color: AppColors.muted, fontSize: 15, fontWeight: FontWeight.w500)),
          ]),
        ),
      );
}

/// Galti + "Dobara try karein".
class ErrorState extends StatelessWidget {
  const ErrorState({super.key, required this.message, this.onRetry});

  final String message;
  final VoidCallback? onRetry;

  @override
  Widget build(BuildContext context) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Container(
              width: 84,
              height: 84,
              decoration: const BoxDecoration(color: AppColors.dangerChip, shape: BoxShape.circle),
              child: const Icon(Icons.cloud_off_outlined, size: 40, color: AppColors.dangerText),
            ),
            const SizedBox(height: 12),
            Text(message, textAlign: TextAlign.center),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              OutlinedButton(onPressed: onRetry, child: const Text(S.retry)),
            ],
          ]),
        ),
      );
}

/// Load hote waqt grey dabbe (khaali screen nahi).
class SkeletonList extends StatelessWidget {
  const SkeletonList({super.key, this.count = 6, this.height = 76});

  final int count;
  final double height;

  @override
  Widget build(BuildContext context) => ListView.separated(
        padding: const EdgeInsets.all(16),
        physics: const NeverScrollableScrollPhysics(),
        itemCount: count,
        separatorBuilder: (_, _) => const SizedBox(height: 10),
        itemBuilder: (_, _) => Container(
          height: height,
          decoration: BoxDecoration(color: AppColors.neutralChip, borderRadius: BorderRadius.circular(16)),
        ),
      );
}

/// Chhota rangeen label (WhatsApp, Poora, 2 RD account ...).
class StatusChip extends StatelessWidget {
  const StatusChip(this.label, {super.key, this.bg = AppColors.neutralChip, this.fg = AppColors.text});

  const StatusChip.success(this.label, {super.key})
      : bg = AppColors.successChip,
        fg = AppColors.successText;
  const StatusChip.danger(this.label, {super.key})
      : bg = AppColors.dangerChip,
        fg = AppColors.dangerText;
  const StatusChip.warn(this.label, {super.key})
      : bg = AppColors.cashChip,
        fg = AppColors.cashChipText;
  const StatusChip.online(this.label, {super.key})
      : bg = AppColors.onlineChip,
        fg = AppColors.onlineChipText;

  final String label;
  final Color bg;
  final Color fg;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
        decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
        child: Text(label, style: TextStyle(color: fg, fontSize: 12.5, fontWeight: FontWeight.w600)),
      );
}

/// Haan/Nahi wala sawaal. true = haan.
Future<bool> confirmDialog(BuildContext context, String text, {String yes = S.ok}) async =>
    await showAdaptiveDialog<bool>(
      context: context,
      builder: (c) => AlertDialog.adaptive(
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text(S.cancel)),
          TextButton(onPressed: () => Navigator.pop(c, true), child: Text(yes)),
        ],
      ),
    ) ??
    false;

/// Neeche chhota sandesh.
void toast(String text) {
  final context = Get.context;
  if (context == null) return;
  ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(text)));
}
