import '../core/strings.dart';
import '../core/ui.dart';

/// List ki har row par chhota "+ Entry" button (seedha customer ki cash entry).
class EntryButton extends StatelessWidget {
  const EntryButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          visualDensity: VisualDensity.compact,
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.add, size: 18),
        label: const Text(S.addEntry),
      );
}
