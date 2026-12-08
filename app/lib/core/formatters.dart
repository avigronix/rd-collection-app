/// Paisa (₹ Indian grouping) aur date (DD-MM-YYYY). Paisa hamesha String/paise me — kabhi double math nahi.
class Fmt {
  Fmt._();

  /// "102300.00" / "102300" / 102300 => "₹1,02,300"; "50.50" => "₹50.50"; "-200" => "-₹200".
  static String rupees(Object? amount) {
    var text = (amount ?? '0').toString().trim();
    final negative = text.startsWith('-');
    if (negative) text = text.substring(1);
    final parts = text.split('.');
    final whole = parts[0].replaceFirst(RegExp(r'^0+(?=\d)'), '');
    var paise = parts.length > 1 ? parts[1].padRight(2, '0').substring(0, 2) : '00';
    final grouped = _indianGroup(whole.isEmpty ? '0' : whole);
    final out = '₹$grouped${paise == '00' ? '' : '.$paise'}';
    return negative ? '-$out' : out;
  }

  static String _indianGroup(String digits) {
    if (digits.length <= 3) return digits;
    final last3 = digits.substring(digits.length - 3);
    var rest = digits.substring(0, digits.length - 3);
    final groups = <String>[];
    while (rest.length > 2) {
      groups.insert(0, rest.substring(rest.length - 2));
      rest = rest.substring(0, rest.length - 2);
    }
    if (rest.isNotEmpty) groups.insert(0, rest);
    return '${groups.join(',')},$last3';
  }

  /// Rupaye ka text => paise (int). "500.5" => 50050. Galat text => null.
  static int? toPaise(String text) {
    final t = text.trim();
    if (!RegExp(r'^\d+(\.\d{1,2})?$').hasMatch(t)) return null;
    final parts = t.split('.');
    final paise = parts.length > 1 ? parts[1].padRight(2, '0') : '00';
    return int.parse(parts[0]) * 100 + int.parse(paise);
  }

  /// Paise => server ke liye "500.50".
  static String paiseToText(int paise) => '${paise ~/ 100}.${(paise % 100).toString().padLeft(2, '0')}';

  /// DateTime / "2026-12-06" => "06-12-2026".
  static String date(Object? value) {
    if (value == null) return '';
    final d = value is DateTime ? value : DateTime.tryParse(value.toString());
    if (d == null) return value.toString();
    return '${_two(d.day)}-${_two(d.month)}-${d.year}';
  }

  /// UTC time (server) => India time "06-12-2026 10:42".
  static String dateTime(Object? value) {
    final d = value is DateTime ? value : DateTime.tryParse(value?.toString() ?? '');
    if (d == null) return '';
    final ist = d.toUtc().add(const Duration(hours: 5, minutes: 30));
    return '${date(ist)} ${_two(ist.hour)}:${_two(ist.minute)}';
  }

  /// Server ko date: "2026-12-06".
  static String apiDate(DateTime d) => '${d.year}-${_two(d.month)}-${_two(d.day)}';

  /// India ka aaj (phone ka timezone kuch bhi ho).
  static DateTime todayIndia() {
    final ist = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
    return DateTime(ist.year, ist.month, ist.day);
  }

  static const _months = ['Jan', 'Feb', 'Mar', 'Apr', 'May', 'Jun', 'Jul', 'Aug', 'Sep', 'Oct', 'Nov', 'Dec'];

  /// "2026-12-06" => "6 Dec".
  static String shortDate(Object? value) {
    final d = value is DateTime ? value : DateTime.tryParse(value?.toString() ?? '');
    return d == null ? '' : '${d.day} ${_months[d.month - 1]}';
  }

  /// "Dec 2026" (ya sirf "Dec").
  static String monthLabel(DateTime m, {bool year = true}) => year ? '${_months[m.month - 1]} ${m.year}' : _months[m.month - 1];

  /// "2026-03-15" => "Mar 2026" (maturity ke liye).
  static String monthYear(Object? value) {
    final d = DateTime.tryParse(value?.toString() ?? '');
    return d == null ? '' : monthLabel(d);
  }

  /// Server ka month: "2026-12".
  static String apiMonth(DateTime m) => '${m.year}-${_two(m.month)}';

  /// UTC time => India "10:42" (aaj ka) ya "06-12-2026 10:42".
  static String timeOrDate(DateTime utc) {
    final ist = utc.toUtc().add(const Duration(hours: 5, minutes: 30));
    final t = '${_two(ist.hour)}:${_two(ist.minute)}';
    final today = todayIndia();
    return DateTime(ist.year, ist.month, ist.day) == today ? t : '${date(ist)} $t';
  }

  static String _two(int n) => n.toString().padLeft(2, '0');
}
