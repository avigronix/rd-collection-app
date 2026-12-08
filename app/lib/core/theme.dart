import 'brand.dart';
import 'ui.dart';

/// Rang aur style ek jagah (docs/UI_NOTES.md). Theme Brand ke rangon se banti hai.
class AppColors {
  AppColors._();

  static const background = Color(0xFFF4F6F5);
  static const card = Color(0xFFFFFFFF);
  static const border = Color(0xFFE3E7EA);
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
  static const postOffice = Color(0xFF7F1D3A);
  static const progressTrack = Color(0xFFEEF1F3);
  // month calendar
  static const dayPoora = Color(0xFFBFE6D8);
  static const dayAdhoora = Color(0xFFFDE4B3);
  static const dayChhoota = Color(0xFFFBCACA);
  static const dayAage = Color(0xFFEEF1F3);
  static const neutralChip = Color(0xFFEEF1F3);
  static const whatsapp = Color(0xFF15803D); // WhatsApp button
  static const messageBubble = Color(0xFFE7F5EE); // message preview
  static final brandSoft = Brand.primary.withValues(alpha: 0.2); // halka brand rang: nav highlight, avatar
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
    appBarTheme: const AppBarTheme(
      backgroundColor: AppColors.background,
      foregroundColor: AppColors.text,
      elevation: 0,
      centerTitle: false,
      titleTextStyle: TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: AppColors.text),
    ),
    textTheme: const TextTheme(
      headlineSmall: TextStyle(fontSize: 22, fontWeight: FontWeight.w700, color: AppColors.text),
      titleMedium: TextStyle(fontSize: 16, fontWeight: FontWeight.w600, color: AppColors.text),
      bodyLarge: TextStyle(fontSize: 15, color: AppColors.text),
      bodyMedium: TextStyle(fontSize: 14, color: AppColors.text),
      bodySmall: TextStyle(fontSize: 12, color: AppColors.muted),
    ),
    cardTheme: const CardThemeData(
      color: AppColors.card,
      elevation: 0,
      margin: EdgeInsets.zero,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.all(Radius.circular(18)),
        side: BorderSide(color: AppColors.border),
      ),
    ),
    inputDecorationTheme: const InputDecorationTheme(
      filled: true,
      fillColor: AppColors.card,
      contentPadding: EdgeInsets.symmetric(horizontal: 16, vertical: 16),
      border: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: AppColors.border)),
      enabledBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: AppColors.border)),
      focusedBorder: OutlineInputBorder(borderRadius: radius, borderSide: BorderSide(color: Brand.primary, width: 2)),
    ),
    filledButtonTheme: FilledButtonThemeData(
      style: FilledButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        textStyle: const TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
      ),
    ),
    outlinedButtonTheme: OutlinedButtonThemeData(
      style: OutlinedButton.styleFrom(
        minimumSize: const Size.fromHeight(52),
        shape: const RoundedRectangleBorder(borderRadius: radius),
        side: const BorderSide(color: AppColors.border),
      ),
    ),
    snackBarTheme: const SnackBarThemeData(behavior: SnackBarBehavior.floating),
  );
}
