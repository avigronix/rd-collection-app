import 'brand.dart';
import 'ui.dart';

/// Rang aur style ek jagah (docs/UI_NOTES.md). Theme Brand ke rangon se banti hai.
class AppColors {
  AppColors._();

  static const background = Color(0xFFF3F6FA);
  static const card = Color(0xFFFFFFFF);
  static const border = Color(0xFFE6EAF0);
  static const text = Color(0xFF0F172A);
  static const muted = Color(0xFF5B6474);
  static const cash = Color(0xFFD97706);
  static const cashChip = Color(0xFFFEF3C7);
  static const cashChipText = Color(0xFF92400E);
  static const online = Color(0xFF4F46E5);
  static const onlineChip = Color(0xFFE0E7FF);
  static const onlineChipText = Color(0xFF3730A3);
  static const successChip = Color(0xFFDCFCE7);
  static const successText = Color(0xFF166534);
  static const dangerChip = Color(0xFFFEE2E2);
  static const dangerText = Color(0xFF991B1B);
  static const editedChip = Color(0xFFFFEDD5);
  static const editedText = Color(0xFF9A3412);
  static const postOffice = Color(0xFF9F1239);
  static const progressTrack = Color(0xFFEEF1F5);
  // month calendar
  static const dayPoora = Color(0xFFBFE6D8);
  static const dayAdhoora = Color(0xFFFDE4B3);
  static const dayChhoota = Color(0xFFFBCACA);
  static const dayAage = Color(0xFFEEF1F5);
  static const neutralChip = Color(0xFFEEF1F5);
  static const whatsapp = Color(0xFF15803D); // WhatsApp button
  static const messageBubble = Color(0xFFE7F5EE); // message preview
  static final brandSoft = Brand.primary.withValues(alpha: 0.14); // halka brand rang: nav highlight

  // Rangeen accent (icon ke dabbe, shortcut, avatar). Har kaam ka apna rang.
  static const indigo = Color(0xFF4F46E5); // online
  static const amber = Color(0xFFD97706); // cash
  static const rose = Color(0xFFE11D48); // late, alert
  static const sky = Color(0xFF0284C7); // vasuli wale, users
  static const violet = Color(0xFF7C3AED); // report
  static const emerald = Color(0xFF059669); // message, poora
  static const orange = Color(0xFFEA580C); // handover

  /// Avatar ke rang: naam ke hisaab se hamesha wahi rang.
  static const avatarColors = [indigo, sky, emerald, violet, amber, rose, Color(0xFF0D9488), orange];
}

/// Hero card (dashboard, hisaab, post office, QR): rang se gradient + halki shadow.
class AppDecor {
  AppDecor._();

  static BoxDecoration hero([Color? base]) {
    final c = base ?? Brand.primaryDark;
    final hsl = HSLColor.fromColor(c);
    final light = hsl
        .withLightness((hsl.lightness + 0.12).clamp(0.0, 0.5))
        .withSaturation(hsl.saturation.clamp(0.0, 0.7))
        .withHue((hsl.hue + 12) % 360)
        .toColor();
    return BoxDecoration(
      gradient: LinearGradient(begin: Alignment.topLeft, end: Alignment.bottomRight, colors: [c, light]),
      borderRadius: BorderRadius.circular(22),
      boxShadow: [BoxShadow(color: c.withValues(alpha: 0.28), blurRadius: 18, offset: const Offset(0, 8))],
    );
  }

  /// Halke rang ka dabba (icon ke peeche).
  static BoxDecoration tint(Color c, {double radius = 14}) =>
      BoxDecoration(color: c.withValues(alpha: 0.12), borderRadius: BorderRadius.circular(radius));
}

ThemeData buildTheme() {
  final scheme = ColorScheme.fromSeed(
    seedColor: Brand.primary,
    primary: Brand.primary,
    secondary: Brand.secondary,
    surface: AppColors.card,
    brightness: Brightness.light,
  );
  const radius = BorderRadius.all(Radius.circular(14));
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: AppColors.background,
    dividerTheme: const DividerThemeData(color: AppColors.border, thickness: 1, space: 1),
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.text,
      surfaceTintColor: Colors.transparent,
      scrolledUnderElevation: 0,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 21, fontWeight: FontWeight.w800, color: AppColors.text, letterSpacing: -0.2),
    ),
    textTheme: const TextTheme(
      headlineSmall: TextStyle(fontSize: 22, fontWeight: FontWeight.w800, color: AppColors.text),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w700, color: AppColors.text),
      bodyLarge: TextStyle(fontSize: 15, color: AppColors.text),
      bodyMedium: TextStyle(fontSize: 14, color: AppColors.text),
      bodySmall: TextStyle(fontSize: 12, color: AppColors.muted),
    ),
    cardTheme: CardThemeData(
      color: AppColors.card,
      elevation: 1.5,
      shadowColor: const Color(0x1A0F172A),
      surfaceTintColor: Colors.transparent,
      margin: EdgeInsets.zero,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
        side: BorderSide(color: Color(0xFFEDF0F4)),
      ),
    ),
    listTileTheme: const ListTileThemeData(iconColor: AppColors.muted),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: AppColors.card,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: AppColors.border)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: AppColors.border)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: Brand.primary, width: 2)),
      prefixIconColor: AppColors.muted,
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
        elevation: 0,
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        side: const BorderSide(color: AppColors.border),
        backgroundColor: AppColors.card,
        textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600),
      ),
    ),
    textButtonTheme: TextButtonThemeData(
      style: TextButton.styleFrom(textStyle: const TextStyle(fontWeight: FontWeight.w600)),
    ),
    // Tabs jaise Baaki / Juda: chuna hua = bhara brand rang
    segmentedButtonTheme: SegmentedButtonThemeData(
      style: ButtonStyle(
        backgroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Brand.primary : AppColors.card),
        foregroundColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.text),
        iconColor: WidgetStateProperty.resolveWith((s) => s.contains(WidgetState.selected) ? Colors.white : AppColors.muted),
        side: const WidgetStatePropertyAll(BorderSide(color: AppColors.border)),
        textStyle: const WidgetStatePropertyAll(TextStyle(fontWeight: FontWeight.w600)),
        shape: const WidgetStatePropertyAll(RoundedRectangleBorder(borderRadius: radius)),
      ),
    ),
    chipTheme: ChipThemeData(
      backgroundColor: AppColors.card,
      selectedColor: Brand.primary,
      checkmarkColor: Colors.white,
      side: const BorderSide(color: AppColors.border),
      shape: const RoundedRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(12))),
      labelStyle: const TextStyle(fontWeight: FontWeight.w600, color: AppColors.text),
      secondaryLabelStyle: const TextStyle(fontWeight: FontWeight.w600, color: Colors.white),
    ),
    floatingActionButtonTheme: const FloatingActionButtonThemeData(
      backgroundColor: Brand.primary,
      foregroundColor: Colors.white,
      elevation: 3,
    ),
    navigationBarTheme: NavigationBarThemeData(
      backgroundColor: AppColors.card,
      surfaceTintColor: Colors.transparent,
      elevation: 8,
      shadowColor: const Color(0x330F172A),
      indicatorColor: AppColors.brandSoft,
      iconTheme: WidgetStateProperty.resolveWith(
          (s) => IconThemeData(color: s.contains(WidgetState.selected) ? Brand.primary : AppColors.muted)),
      labelTextStyle: WidgetStateProperty.resolveWith((s) => TextStyle(
            fontSize: 12,
            fontWeight: s.contains(WidgetState.selected) ? FontWeight.w700 : FontWeight.w500,
            color: s.contains(WidgetState.selected) ? Brand.primary : AppColors.muted,
          )),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
