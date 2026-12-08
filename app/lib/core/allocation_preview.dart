import 'formatters.dart';

/// BINA NET entry ka hisaab (sirf dikhane ke liye — sync ke baad server ka hisaab hi sahi maana jaata hai).
/// Wahi niyam (root 4.2): 1. aaj  2. pichhle baaki din  3. aage ke din (agle mahine ke end tak).
/// Phone me har din ka hisaab nahi hota, isliye account ke jod (baaki, aaj, advance) se andaza lagta hai.
/// Saara paisa paise (int) me — kabhi double nahi.
class PreviewResult {
  PreviewResult({
    required this.toToday,
    required this.toPrev,
    required this.ahead,
    required this.overLimit,
    required this.limit,
    required this.allPaid,
  });

  final int toToday;
  final int toPrev;
  final List<(DateTime, int)> ahead; // aage ke din: (din, paise)
  final int overLimit; // advance limit se zyada (online hota to server mana karta)
  final DateTime limit; // advance kab tak
  final bool allPaid;

  int get toAhead => ahead.fold(0, (s, e) => s + e.$2);
}

class AllocationPreview {
  AllocationPreview._();

  /// account = server ka account json (RdAccount.json). amount paise me.
  static PreviewResult run(Map<String, dynamic> account, int amount, DateTime today, {bool skipSundays = false}) {
    int p(String k) => Fmt.toPaise((account[k] ?? '0').toString()) ?? 0;
    final todayLeft = _atLeast0(p('today_due') - p('today_paid'));
    final prevBaaki = _atLeast0(p('baaki') - todayLeft);
    var left = amount;

    final toToday = left < todayLeft ? left : todayLeft;
    left -= toToday;
    final toPrev = left < prevBaaki ? left : prevBaaki;
    left -= toPrev;

    final limit = DateTime(today.year, today.month + 2, 0); // agle mahine ka aakhri din
    final ahead = <(DateTime, int)>[];
    var alreadyAhead = p('advance'); // pehle se aage gaya paisa aage ke din pehle bharta hai
    if (left > 0) {
      final dues = duesBetween(account, today.add(const Duration(days: 1)), limit, skipSundays: skipSundays);
      for (final (day, due) in dues) {
        var space = due;
        final used = alreadyAhead < space ? alreadyAhead : space;
        alreadyAhead -= used;
        space -= used;
        if (space <= 0) continue;
        final put = left < space ? left : space;
        ahead.add((day, put));
        left -= put;
        if (left == 0) break;
      }
    }
    return PreviewResult(
      toToday: toToday,
      toPrev: toPrev,
      ahead: ahead,
      overLimit: left,
      limit: limit,
      allPaid: account['all_paid'] == true,
    );
  }

  /// "₹600 = aaj ₹100 + pichhla baaki ₹400 + 7 Dec ka ₹100"
  static String text(int amount, PreviewResult r) {
    final bits = <String>[
      if (r.toToday > 0) 'aaj ${_rs(r.toToday)}',
      if (r.toPrev > 0) 'pichhla baaki ${_rs(r.toPrev)}',
      for (final (d, v) in r.ahead) '${Fmt.shortDate(d)} ka ${_rs(v)}',
    ];
    return bits.isEmpty ? _rs(amount) : '${_rs(amount)} = ${bits.join(' + ')}';
  }

  /// Entry ke baad account ke naye jod (phone par turant dikhane ke liye).
  static Map<String, dynamic> applyTo(Map<String, dynamic> account, PreviewResult r, DateTime today) {
    int p(String k) => Fmt.toPaise((account[k] ?? '0').toString()) ?? 0;
    final aheadThisMonth =
        r.ahead.where((e) => e.$1.month == today.month && e.$1.year == today.year).fold(0, (s, e) => s + e.$2);
    final yog = p('month_yog');
    var jama = p('month_jama') + r.toToday + r.toPrev + aheadThisMonth;
    if (yog > 0 && jama > yog) jama = yog;
    return {
      ...account,
      'baaki': Fmt.paiseToText(_atLeast0(p('baaki') - r.toToday - r.toPrev)),
      'today_paid': Fmt.paiseToText(p('today_paid') + r.toToday),
      'advance': Fmt.paiseToText(p('advance') + r.toAhead + r.overLimit),
      'month_jama': Fmt.paiseToText(jama),
      'month_shesh': Fmt.paiseToText(_atLeast0(yog - jama)),
      'total_jama': Fmt.paiseToText(p('total_jama') + r.toToday + r.toPrev + r.toAhead + r.overLimit),
    };
  }

  /// Har din ka due (server ke make_dues jaisa): roz D jab tak mahine ka jod M na ho;
  /// M tak na pahunche to bacha hua (shesh) mahine ke aakhri due din par.
  static List<(DateTime, int)> duesBetween(Map<String, dynamic> account, DateTime from, DateTime to,
      {bool skipSundays = false}) {
    final monthly = Fmt.toPaise((account['monthly_amount'] ?? '0').toString()) ?? 0;
    final daily = Fmt.toPaise((account['daily_amount'] ?? '0').toString()) ?? 0;
    final duesFrom = DateTime.parse((account['dues_from'] ?? account['opening_date']) as String);
    final opening = DateTime.parse(account['opening_date'] as String);
    final maturity = account['maturity_date'] == null
        ? DateTime(opening.year, opening.month + 60, opening.day)
        : DateTime.parse(account['maturity_date'] as String);
    final lastDue = DateTime(maturity.year, maturity.month, 0); // maturity mahine se pehle tak
    if (monthly <= 0 || daily <= 0) return const [];

    final out = <(DateTime, int)>[];
    var month = DateTime(from.year, from.month);
    while (!month.isAfter(to)) {
      final monthEnd = DateTime(month.year, month.month + 1, 0);
      var day = duesFrom.isAfter(month) ? duesFrom : month;
      final end = lastDue.isBefore(monthEnd) ? lastDue : monthEnd;
      final dueDays = <DateTime>[];
      while (!day.isAfter(end)) {
        if (!(skipSundays && day.weekday == DateTime.sunday)) dueDays.add(day);
        day = DateTime(day.year, day.month, day.day + 1);
      }
      final dues = <DateTime, int>{};
      var left = monthly;
      for (final d in dueDays) {
        if (left <= 0) break;
        final a = daily < left ? daily : left;
        dues[d] = a;
        left -= a;
      }
      if (left > 0 && dueDays.isNotEmpty) dues[dueDays.last] = (dues[dueDays.last] ?? 0) + left;
      for (final e in dues.entries) {
        if (!e.key.isBefore(from) && !e.key.isAfter(to)) out.add((e.key, e.value));
      }
      month = DateTime(month.year, month.month + 1);
    }
    return out;
  }

  static int _atLeast0(int x) => x < 0 ? 0 : x;

  static String _rs(int paise) => Fmt.rupees(Fmt.paiseToText(paise));
}
