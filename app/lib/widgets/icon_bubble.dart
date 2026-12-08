import '../core/theme.dart';
import '../core/ui.dart';

/// Rangeen halke dabbe me icon (shortcut, aaj ka kaam, settings). filled = poora bhara rang.
class IconBubble extends StatelessWidget {
  const IconBubble(this.icon, this.color, {super.key, this.size = 44, this.filled = false});

  final IconData icon;
  final Color color;
  final double size;
  final bool filled;

  @override
  Widget build(BuildContext context) => Container(
        width: size,
        height: size,
        decoration: filled
            ? BoxDecoration(
                color: color,
                borderRadius: BorderRadius.circular(size * 0.32),
                boxShadow: [BoxShadow(color: color.withValues(alpha: 0.35), blurRadius: 10, offset: const Offset(0, 4))],
              )
            : AppDecor.tint(color, radius: size * 0.32),
        child: Icon(icon, color: filled ? Colors.white : color, size: size * 0.5),
      );
}
