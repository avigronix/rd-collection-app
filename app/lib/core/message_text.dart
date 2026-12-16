import 'formatters.dart';

/// Customer ka message (WhatsApp/SMS) phone par hi banta hai — bina net bhi.
/// Template server se sync me aate hain (admin Settings me badal sakta hai); kabhi sync na hua ho to ye default.
/// Server ke logic/messages.py jaisa: customer ke saare CHALU khaton ka jod + {hisaab} (paisa kin dino me gaya).
class MessageText {
  MessageText._();

  static const defaults = {
    'paisa_jama': '{naam} ji, RD me {amount} jama ({mode}), {date}. Liya: {liya}.\n{hisaab}\n'
        'Is mahine: {mahina_jama} / {mahina_yog} · Baaki {mahina_shesh}',
    'kam_diya': '{naam} ji, RD me {amount} jama ({mode}), {date}. Liya: {liya}.\n{hisaab}\n'
        'Aaj tak {baaki} baaki. Is mahine: {mahina_jama} / {mahina_yog}',
  };

  static const _band = ['discontinued', 'matured', 'closed'];

  /// {naam} => value. Anjaan khana jaisa hai waisa (crash nahi).
  static String fill(String template, Map<String, String> values) =>
      template.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) => values[m[1]] ?? m[0]!);

  /// Entry ka message. accounts = entry ke BAAD ke customer ke khate; hisaab = har khata alag line
  /// ("RD ..1234: 1–6 Dec ₹600\nKhata 2: 4–5 Dec ₹400"; ek khata => "1–6 Dec ₹600").
  static String forPayment({
    required Map<String, String> templates,
    required Map<String, dynamic> customer,
    required List<Map<String, dynamic>> accounts,
    required String amount,
    required String mode,
    required DateTime date,
    required String liya,
    required String hisaab,
  }) {
    final open = accounts.where((a) => !_band.contains(a['status'])).toList();
    int total(String k) => open.fold(0, (s, a) => s + (Fmt.toPaise('${a[k] ?? 0}') ?? 0));
    String rs(int p) => Fmt.rupees(Fmt.paiseToText(p < 0 ? 0 : p));
    final baaki = total('baaki');
    final type = baaki > 0 && date == Fmt.todayIndia() ? 'kam_diya' : 'paisa_jama';
    final values = {
      'naam': '${customer['name'] ?? ''}',
      'code': '${customer['qr_code'] ?? ''}',
      'po_no': open.map((a) => a['po_account_no']).whereType<String>().join(', '),
      'monthly': rs(total('monthly_amount')),
      'daily': rs(total('daily_amount')),
      'mahina': Fmt.monthLabel(Fmt.todayIndia()),
      'baaki': rs(baaki),
      'aaj_baaki': rs(total('today_due') - total('today_paid')),
      'mahina_jama': rs(total('month_jama')),
      'mahina_yog': rs(total('month_yog')),
      'mahina_shesh': rs(total('month_shesh')),
      'amount': Fmt.rupees(amount),
      'mode': mode == 'online' ? 'Online' : 'Cash',
      'date': Fmt.date(date),
      'liya': liya,
      'hisaab': hisaab,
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
