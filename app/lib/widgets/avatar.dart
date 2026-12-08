import '../core/theme.dart';
import '../core/ui.dart';

/// Gol naam ke akshar (RK). Rang naam ke aksharon se: har customer ka apna rang, hamesha wahi.
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.initials, this.size = 48});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) {
    final color = AppColors.avatarColors[initials.codeUnits.fold(0, (a, b) => a + b) % AppColors.avatarColors.length];
    return CircleAvatar(
      radius: size / 2,
      backgroundColor: color.withValues(alpha: 0.14),
      child: Text(initials, style: TextStyle(color: color, fontWeight: FontWeight.w800, fontSize: size * 0.36)),
    );
  }
}
