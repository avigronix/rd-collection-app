import 'formatters.dart';

/// Phone ka hisaab (net ho ya na ho) — server ke logic/allocation.py jaisa hi niyam (root 4.2):
/// entry CUSTOMER ki hai; paisa uske saare khaton ke din-ba-din bharta hai, sabse purana baaki din pehle
/// (same din => purana khata pehle), phir aaj, phir aage. Koi advance limit nahi.
/// Har entry purane din pehle bharti hai, isliye "kaunsa din kitna bhara" sirf customer ke KUL jama
/// (har khate ka `jama_app` jod) se nikal aata hai. Sync ke baad server ka hisaab hi pakka.
/// Saara paisa paise (int) me — kabhi double nahi.
class Slot {
  const Slot(this.account, this.day, this.due);

  final int account; // account id
  final DateTime day;
  final int due; // paise
}

/// Nayi entry ka hisaab: pehle / baad me har (khata, din) me kitna, aur is entry ke hisse.
class HisaabResult {
  HisaabResult({required this.before, required this.after, required this.parts, required this.extra});

  final Map<(int, DateTime), int> before; // entry se pehle
  final Map<(int, DateTime), int> after; // entry ke baad
  final List<(int, DateTime, int)> parts; // is entry ka paisa: (khata, din, paise)
  final int extra; // saari kisht se zyada (kahin due nahi)
}

class Hisaab {
  Hisaab._();

  static const band = ['discontinued', 'matured', 'closed'];

  static int _p(Map<String, dynamic> a, String key) => Fmt.toPaise((a[key] ?? '0').toString()) ?? 0;

  static DateTime _date(Object? v) {
    final d = DateTime.parse(v as String);
    return DateTime(d.year, d.month, d.day);
  }

  static DateTime _monthEnd(DateTime m) => DateTime(m.year, m.month + 1, 0);

  /// Aakhri due din: maturity mahine se pehle wala din (normal RD me 60 mahine).
  static DateTime lastDueDay(Map<String, dynamic> a) {
    final opening = _date(a['opening_date']);
    final maturity =
        a['maturity_date'] == null ? DateTime(opening.year, opening.month + 60, opening.day) : _date(a['maturity_date']);
    var last = DateTime(maturity.year, maturity.month, 0);
    if (band.contains(a['status']) && a['band_on'] != null) {
      final b = _date(a['band_on']);
      if (b.isBefore(last)) last = b; // band khata: band hone ke din tak hi due
    }
    return last;
  }

  /// Har due din => paise (server ka make_dues): roz D jab tak mahine ka jod M na ho; M tak na pahunche to
  /// bacha hua (shesh) mahine ke aakhri due din par. Jo din due nahi (31 Dec, Sunday chhodo) wo map me nahi.
  static Map<DateTime, int> dues(Map<String, dynamic> a, {bool skipSundays = false}) {
    final monthly = _p(a, 'monthly_amount'), daily = _p(a, 'daily_amount');
    final out = <DateTime, int>{};
    if (monthly <= 0 || daily <= 0) return out;
    final from = _date(a['dues_from'] ?? a['opening_date']);
    final last = lastDueDay(a);
    var month = DateTime(from.year, from.month);
    while (!month.isAfter(last)) {
      var day = from.isAfter(month) ? from : month;
      final end = _monthEnd(month).isAfter(last) ? last : _monthEnd(month);
      final dueDays = <DateTime>[];
      while (!day.isAfter(end)) {
        if (!(skipSundays && day.weekday == DateTime.sunday)) dueDays.add(day);
        day = DateTime(day.year, day.month, day.day + 1);
      }
      var left = monthly;
      for (final d in dueDays) {
        if (left <= 0) break;
        final put = daily < left ? daily : left;
        out[d] = put;
        left -= put;
      }
      if (left > 0 && dueDays.isNotEmpty) out[dueDays.last] = (out[dueDays.last] ?? 0) + left;
      month = DateTime(month.year, month.month + 1);
    }
    return out;
  }

  /// Khaton ka kram: purana khata pehle (khulne ki date, serial, id).
  static List<Map<String, dynamic>> ordered(List<Map<String, dynamic>> accounts) => [...accounts]
    ..sort((a, b) {
      final c = (a['opening_date'] as String).compareTo(b['opening_date'] as String);
      if (c != 0) return c;
      final s = ((a['serial_no'] as int?) ?? 0).compareTo((b['serial_no'] as int?) ?? 0);
      return s != 0 ? s : (a['id'] as int).compareTo(b['id'] as int);
    });

  /// Customer ke saare due din, purane pehle (same din => purana khata pehle).
  static List<Slot> slots(List<Map<String, dynamic>> accounts, {bool skipSundays = false}) {
    final list = ordered(accounts);
    final order = {for (var i = 0; i < list.length; i++) list[i]['id'] as int: i};
    final out = <Slot>[
      for (final a in list)
        for (final e in dues(a, skipSundays: skipSundays).entries) Slot(a['id'] as int, e.key, e.value),
    ];
    out.sort((x, y) {
      final c = x.day.compareTo(y.day);
      return c != 0 ? c : order[x.account]!.compareTo(order[y.account]!);
    });
    return out;
  }

  /// `total` paisa purane din pehle bharo => {(khata, din): paise}.
  static Map<(int, DateTime), int> fill(List<Slot> slots, int total) {
    final out = <(int, DateTime), int>{};
    for (final s in slots) {
      if (total <= 0) break;
      final put = s.due < total ? s.due : total;
      out[(s.account, s.day)] = put;
      total -= put;
    }
    return out;
  }

  /// Customer ka ab tak app me aaya kul paisa (har khate ka jama_app).
  static int jamaApp(List<Map<String, dynamic>> accounts) => accounts.fold(0, (s, a) => s + _p(a, 'jama_app'));

  /// Nayi entry `amount` (paise) kahan jayegi.
  static HisaabResult run(List<Map<String, dynamic>> accounts, int amount, {bool skipSundays = false}) {
    final all = slots(accounts, skipSundays: skipSundays);
    final had = jamaApp(accounts);
    final before = fill(all, had);
    final after = fill(all, had + amount);
    final parts = <(int, DateTime, int)>[];
    for (final s in all) {
      final diff = (after[(s.account, s.day)] ?? 0) - (before[(s.account, s.day)] ?? 0);
      if (diff > 0) parts.add((s.account, s.day, diff));
    }
    final used = parts.fold(0, (s, p) => s + p.$3);
    return HisaabResult(before: before, after: after, parts: parts, extra: amount - used);
  }

  // ---------------------------------------------------------------- text (server ke allocation_text jaisa)

  static String _rs(int paise) => Fmt.rupees(Fmt.paiseToText(paise));

  static String _short(DateTime d) => Fmt.shortDate(d);

  /// [(12 Dec, 100), (13 Dec, 100)] => "12–13 Dec"; ek din => "12 Dec".
  static String daysRange(List<(DateTime, int)> rows) {
    final days = rows.map((r) => r.$1).toList()..sort();
    if (days.first == days.last) return _short(days.first);
    final sameMonth = days.first.month == days.last.month && days.first.year == days.last.year;
    return '${sameMonth ? days.first.day : _short(days.first)}–${_short(days.last)}';
  }

  /// [(12 Dec, 100), (13 Dec, 100)] => "12–13 Dec ₹200"; ek din => "12 Dec ₹100".
  static String daysText(List<(DateTime, int)> rows) => '${daysRange(rows)} ${_rs(rows.fold(0, (s, r) => s + r.$2))}';

  /// Entry ka paisa khata-wise: {khata id: [(din, paise)]} — khaton ka kram wahi jo bharne ka.
  /// parts = phone ka hisaab (HisaabResult.parts) ya server ke allocations.
  static Map<int, List<(DateTime, int)>> group(List<(int, DateTime, int)> parts) {
    final out = <int, List<(DateTime, int)>>{};
    for (final (acc, day, v) in parts) {
      (out[acc] ??= []).add((day, v));
    }
    return out;
  }

  /// Har khata ke din kis din tak poore bhare hain (bharaav `filled` ke hisaab se). Ek bhi din poora nahi => null.
  static Map<int, DateTime?> paidTill(List<Map<String, dynamic>> accounts, Map<(int, DateTime), int> filled,
      {bool skipSundays = false}) {
    final out = <int, DateTime?>{};
    for (final a in accounts) {
      final id = a['id'] as int;
      DateTime? till;
      final days = dues(a, skipSundays: skipSundays).entries.toList()..sort((x, y) => x.key.compareTo(y.key));
      for (final e in days) {
        if ((filled[(id, e.key)] ?? 0) < e.value) break;
        till = e.key;
      }
      out[id] = till;
    }
    return out;
  }

  /// Khata aaj chal raha hai? (due shuru ho chuke aur aakhri due din abhi aage). Purani kisht wale khate
  /// ke due agle mahine se shuru hote hain — tab tak "roz kul" me nahi gine jate.
  static bool runningOn(Map<String, dynamic> a, DateTime today) {
    if (band.contains(a['status'])) return false;
    final from = _date(a['dues_from'] ?? a['opening_date']);
    return !from.isAfter(today) && !lastDueDay(a).isBefore(today);
  }

  /// Har khate ka hissa alag: ["RD ..1234: 1–6 Dec ₹600", "Khata 2: 4–5 Dec ₹400", "₹X kisht se zyada"].
  /// Ek hi khata => bina naam. Raseed ek line me (" · "), WhatsApp alag lines me (server ke allocation_bits jaisa).
  static List<String> bits(List<(int, DateTime, int)> parts, int extra, Map<int, String> labels) {
    final byAccount = group(parts);
    return [
      for (final e in byAccount.entries)
        byAccount.length > 1 && (labels[e.key] ?? '').isNotEmpty
            ? '${labels[e.key]}: ${daysText(e.value)}'
            : daysText(e.value),
      if (extra > 0) '${_rs(extra)} kisht se zyada',
    ];
  }

  /// "₹600 = 3–8 Dec ₹600" / "₹1,000 = RD ..1234: 1–6 Dec ₹600 · Khata 2: 4–5 Dec ₹400" / "· ₹X kisht se zyada".
  static String text(int amount, HisaabResult r, Map<int, String> labels) {
    final b = bits(r.parts, r.extra, labels);
    return b.isEmpty ? _rs(amount) : '${_rs(amount)} = ${b.join(' · ')}';
  }

  // ---------------------------------------------------------------- khata ka naya jod (bina net entry ke baad)

  /// Account ke jod (baaki, aaj, is mahina, advance, jama_app) is bharaav (`filled`) ke hisaab se.
  static Map<String, dynamic> summary(Map<String, dynamic> a, Map<(int, DateTime), int> filled, DateTime today,
      {bool skipSundays = false}) {
    final id = a['id'] as int;
    final d = dues(a, skipSundays: skipSundays);
    final monthStart = DateTime(today.year, today.month);
    int dueTill = 0, paidTill = 0, todayPaid = 0, month = 0, ahead = 0, total = 0, yog = 0;
    for (final e in d.entries) {
      if (!e.key.isAfter(today)) dueTill += e.value;
      if (!e.key.isBefore(monthStart) && !e.key.isAfter(_monthEnd(monthStart))) yog += e.value;
    }
    for (final e in filled.entries) {
      if (e.key.$1 != id) continue;
      final day = e.key.$2, v = e.value;
      total += v;
      if (!day.isAfter(today)) paidTill += v;
      if (day == today) todayPaid += v;
      if (day.isAfter(today)) ahead += v;
      if (!day.isBefore(monthStart) && !day.isAfter(_monthEnd(monthStart))) month += v;
    }
    final old = (a['old_installments'] as int?) ?? 0;
    final monthly = _p(a, 'monthly_amount');
    final allDue = d.values.fold(0, (s, v) => s + v);
    String t(int p) => Fmt.paiseToText(p < 0 ? 0 : p);
    return {
      ...a,
      'baaki': t(dueTill - paidTill),
      'today_due': t(d[today] ?? 0),
      'today_paid': t(todayPaid),
      'month_jama': t(month),
      'month_yog': t(yog > 0 ? monthly : 0),
      'month_shesh': t((yog > 0 ? monthly : 0) - month),
      'advance': t(ahead),
      'all_paid': total >= allDue,
      'jama_app': t(total),
      'total_jama': t(monthly * old + total),
    };
  }

  // ---------------------------------------------------------------- calendar (server ke /month jaisa)

  /// Ek khate ka mahina: har din {date, due, paid, status, is_today, new} — `new` = is entry se bhara.
  /// status: poora / adhoora (aadha hara, aadha laal) / chhoota / aage / no_due.
  static List<Map<String, dynamic>> monthDays(Map<String, dynamic> a, DateTime month, DateTime today,
      {required Map<(int, DateTime), int> filled, Map<(int, DateTime), int>? before, bool skipSundays = false}) {
    final id = a['id'] as int;
    final d = dues(a, skipSundays: skipSundays);
    final out = <Map<String, dynamic>>[];
    for (var day = DateTime(month.year, month.month); day.month == month.month; day = DateTime(day.year, day.month, day.day + 1)) {
      final due = d[day] ?? 0, got = filled[(id, day)] ?? 0;
      final String status;
      if (got > 0 && got >= due) {
        status = 'poora';
      } else if (got > 0) {
        status = 'adhoora';
      } else if (due == 0) {
        status = 'no_due';
      } else if (day.isBefore(today)) {
        status = 'chhoota';
      } else {
        status = 'aage';
      }
      out.add({
        'date': Fmt.apiDate(day),
        'due': Fmt.paiseToText(due),
        'paid': Fmt.paiseToText(got),
        'status': status,
        'is_today': day == today,
        'new': before != null && got > (before[(id, day)] ?? 0),
      });
    }
    return out;
  }

  /// Adhoore din (kuch aaya, poora nahi): calendar ke neeche list — jama karna / hua / baaki.
  static List<Map<String, dynamic>> partialDays(List<Map<String, dynamic>> days) => [
        for (final d in days)
          if (d['status'] == 'adhoora')
            {
              'date': d['date'],
              'due': d['due'],
              'paid': d['paid'],
              'baaki': Fmt.paiseToText((Fmt.toPaise(d['due'] as String) ?? 0) - (Fmt.toPaise(d['paid'] as String) ?? 0)),
            },
      ];
}
