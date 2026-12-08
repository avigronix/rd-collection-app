import 'package:flutter/services.dart';

import '../core/theme.dart';
import '../core/ui.dart';

/// 4 gol (kitne digit bhare) + bade number buttons. Pura hote hi onDone.
class PinPad extends StatelessWidget {
  const PinPad({super.key, required this.length, required this.onDigit, required this.onBack, this.enabled = true});

  final int length; // abhi kitne digit bhare
  final ValueChanged<String> onDigit;
  final VoidCallback onBack;
  final bool enabled;

  @override
  Widget build(BuildContext context) {
    final primary = Theme.of(context).colorScheme.primary;
    return Column(mainAxisSize: MainAxisSize.min, children: [
      Row(
        mainAxisAlignment: MainAxisAlignment.center,
        children: List.generate(
          4,
          (i) => Container(
            key: ValueKey('pin-dot-$i'),
            margin: const EdgeInsets.all(10),
            width: 18,
            height: 18,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: i < length ? primary : Colors.transparent,
              border: Border.all(color: i < length ? primary : AppColors.muted, width: 2),
            ),
          ),
        ),
      ),
      const SizedBox(height: 24),
      for (final row in const [
        ['1', '2', '3'],
        ['4', '5', '6'],
        ['7', '8', '9'],
        ['', '0', '<'],
      ])
        Row(mainAxisAlignment: MainAxisAlignment.center, children: [for (final k in row) _key(context, k)]),
    ]);
  }

  Widget _key(BuildContext context, String k) {
    if (k.isEmpty) return const SizedBox(width: 88, height: 72);
    final isBack = k == '<';
    return SizedBox(
      width: 88,
      height: 72,
      child: TextButton(
        key: ValueKey('pin-key-$k'),
        onPressed: !enabled
            ? null
            : () {
                HapticFeedback.selectionClick();
                isBack ? onBack() : onDigit(k);
              },
        style: TextButton.styleFrom(shape: const CircleBorder()),
        child: isBack
            ? const Icon(Icons.backspace_outlined, size: 26, semanticLabel: 'Mitao')
            : Text(k, style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w500, color: AppColors.text)),
      ),
    );
  }
}
