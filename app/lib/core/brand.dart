import 'ui.dart';

/// WHITE-LABEL: naye client ke liye sirf ye file + assets/brand/ badlein (dekhein WHITE_LABEL.md).
/// Feature code me koi naam, rang, logo, phone ya URL hardcode nahi hota — sab yahan se aata hai.
class Brand {
  Brand._();

  static const appName = 'RD Collection';
  static const companyName = 'RD Collection'; // receipt / QR card par
  static const developerCredit = 'Avigronix Technologies';

  // Rang (docs/UI_NOTES.md ke design tokens)
  static const primary = Color(0xFF0E7C66); // teal: buttons, active tab
  static const primaryDark = Color(0xFF0E4F43); // dashboard hero
  static const secondary = Color(0xFF4F46E5); // online

  // Logo (assets/brand/)
  static const logo = 'assets/brand/logo.png';
  static const logoWide = 'assets/brand/logo_wide.png';

  // Support
  static const supportPhone = '9000000000'; // TODO client ka number
  static const supportWhatsApp = '9000000000';

  // Server (production). Development me --dart-define=SERVER_URL=... se badlein (config.dart).
  static const serverUrl = 'https://rd.example.in';

  // Raseed / message
  static const receiptHeader = 'RD Collection';
  static const receiptFooter = 'Dhanyavaad. Har entry app me dekhein.';
  static const messagePrefix = '';

  static const locale = 'en_IN';
  static const currency = '₹';
}
