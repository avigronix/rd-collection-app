import '../core/brand.dart';
import '../core/ui.dart';

/// Brand ka logo (assets/brand/logo.png).
class BrandLogo extends StatelessWidget {
  const BrandLogo({super.key, this.size = 72});

  final double size;

  @override
  Widget build(BuildContext context) => ClipRRect(
        borderRadius: BorderRadius.circular(size * 0.22),
        child: Image.asset(Brand.logo, width: size, height: size, cacheWidth: (size * 3).round()),
      );
}
