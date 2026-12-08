import '../core/theme.dart';
import '../core/ui.dart';

/// Section ka naam (AAJ KA KAAM): chhoti rangeen line + bade akshar. Daaye optional button (Sab dekho).
class SectionTitle extends StatelessWidget {
  const SectionTitle(this.text, {super.key, this.action, this.padding = const EdgeInsets.fromLTRB(2, 8, 2, 8)});

  final String text;
  final Widget? action;
  final EdgeInsets padding;

  @override
  Widget build(BuildContext context) => Padding(
        padding: padding,
        child: Row(children: [
          Container(
            width: 4,
            height: 16,
            decoration: BoxDecoration(color: Theme.of(context).colorScheme.primary, borderRadius: BorderRadius.circular(2)),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(text.toUpperCase(),
                style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w800, fontSize: 13, letterSpacing: 0.6)),
          ),
          ?action,
        ]),
      );
}
