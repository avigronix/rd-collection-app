import '../core/brand.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// Gol naam ke akshar (RK).
class Avatar extends StatelessWidget {
  const Avatar({super.key, required this.initials, this.size = 48});

  final String initials;
  final double size;

  @override
  Widget build(BuildContext context) => CircleAvatar(
        radius: size / 2,
        backgroundColor: AppColors.brandSoft,
        child: Text(initials,
            style: TextStyle(color: Brand.primaryDark, fontWeight: FontWeight.w700, fontSize: size * 0.36)),
      );
}
