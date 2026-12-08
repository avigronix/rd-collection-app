import 'formatters.dart';

/// Customer ka message (WhatsApp/SMS) phone par hi banta hai — bina net bhi.
/// Template server se sync me aate hain (admin Settings me badal sakta hai); kabhi sync na hua ho to ye default.
class MessageText {
  MessageText._();

  static const defaults = {
    'paisa_jama': '{naam} ji, RD A/c {code} me {amount} jama ({mode}), {date}. Liya: {liya}. '
        'Is mahine: {mahina_jama} / {mahina_yog} · Baaki {mahina_shesh}',
    'kam_diya': '{naam} ji, RD A/c {code} me {amount} jama ({mode}), {date}. Liya: {liya}. '
        'Aaj tak {baaki} baaki. Is mahine: {mahina_jama} / {mahina_yog}',
  };

  /// {naam} => value. Anjaan khana jaisa hai waisa (crash nahi).
  static String fill(String template, Map<String, String> values) =>
      template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => values[m[1]] ?? m[0]!);

  /// Entry ka message. account = entry ke BAAD ka account json; customer = customer json.
  static String forPayment({
    required Map<String, String> templates,
    required Map<String, dynamic> customer,
    required Map<String, dynamic> account,
    required String amount,
    required String mode,
    required DateTime date,
    required String liya,
  }) {
    String rs(String k) => Fmt.rupees(account[k] ?? '0');
    final todayLeft = (Fmt.toPaise('${account['today_due'] ?? 0}') ?? 0) - (Fmt.toPaise('${account['today_paid'] ?? 0}') ?? 0);
    final short = (Fmt.toPaise('${account['baaki'] ?? 0}') ?? 0) > 0;
    final type = short ? 'kam_diya' : 'paisa_jama';
    final values = {
      'naam': '${customer['name'] ?? ''}',
      'code': '${account['qr_code'] ?? ''}',
      'po_no': '${account['po_account_no'] ?? ''}',
      'monthly': rs('monthly_amount'),
      'daily': rs('daily_amount'),
      'opening': Fmt.date(account['opening_date']),
      'maturity': Fmt.date(account['maturity_date']),
      'mahina': Fmt.monthLabel(Fmt.todayIndia()),
      'baaki': rs('baaki'),
      'aaj_baaki': Fmt.rupees(Fmt.paiseToText(todayLeft < 0 ? 0 : todayLeft)),
      'mahina_jama': rs('month_jama'),
      'mahina_yog': rs('month_yog'),
      'mahina_shesh': rs('month_shesh'),
      'amount': Fmt.rupees(amount),
      'mode': mode == 'online' ? 'Online' : 'Cash',
      'date': Fmt.date(date),
      'liya': liya,
    };
    final template = (templates[type]?.isNotEmpty ?? false) ? templates[type]! : defaults[type]!;
    var text = fill(template, values);
    final khata = customer['khata_url'];
    if (customer['message_channel'] == 'sms' && khata != null) text += ' Khata: $khata';
    return text;
  }

  /// WhatsApp / SMS kholne ka link (server jaisa).
  static String link(String channel, String mobile, String text) => channel == 'sms'
      ? 'sms:+91$mobile?body=${Uri.encodeComponent(text)}'
      : 'https://wa.me/91$mobile?text=${Uri.encodeComponent(text)}';
}
