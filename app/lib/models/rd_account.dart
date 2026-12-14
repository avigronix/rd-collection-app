import 'dart:convert';

import '../core/formatters.dart';

/// RD account + aaj ka hisaab (baaki, mahina jama/yog/shesh ...) — sab server se, app khud nahi ginta.
class RdAccount {
  RdAccount(this.json);

  final Map<String, dynamic> json;

  factory RdAccount.fromJson(Map<String, dynamic> j) => RdAccount(j);
  factory RdAccount.fromDb(Map<String, Object?> row) =>
      RdAccount(Map<String, dynamic>.from(jsonDecode(row['json'] as String) as Map));

  Map<String, dynamic> toJson() => json;
  Map<String, Object?> toDb() => {
    'id': id,
    'customer_id': customerId,
    'serial_no': json['serial_no'],
    'qr_code': qrCode,
    'status': status,
    'active': active ? 1 : 0,
    'baaki_paise': Fmt.toPaise(baaki) ?? 0,
    'json': jsonEncode(json),
  };

  int get id => json['id'] as int;
  int get customerId => json['customer_id'] as int;
  String get qrCode => json['qr_code'] as String? ?? ''; // purana har-khate wala code (naye me khaali)

  /// Chhota naam: "RD ..1234" / purana code / "Khata 2" (+ " · khata-dharak") (server deta hai; bina net bane khate me khud).
  String get label {
    final l = json['label'] as String? ?? '';
    if (l.isNotEmpty) return l;
    final po = poAccountNo ?? '';
    final base = po.length >= 4
        ? 'RD ..${po.substring(po.length - 4)}'
        : qrCode.isNotEmpty ? qrCode : 'Khata ${json['serial_no'] ?? ''}';
    final h = holderName ?? '';
    return h.isEmpty ? base : '$base · $h';
  }

  /// Post Office me khata kiske naam (head customer se alag ho tab), jaise biwi / bhai.
  String? get holderName => json['holder_name'] as String?;
  String? get poAccountNo => json['po_account_no'] as String?;
  bool get poNoMissing => json['po_no_missing'] as bool? ?? poAccountNo == null;
  String? get aslaasNo => json['aslaas_no'] as String?;
  String? get postOfficeName => json['post_office_name'] as String?;
  String get monthly => _money('monthly_amount');
  String get daily => _money('daily_amount');
  String get openingDate => json['opening_date'] as String? ?? '';
  String? get maturityDate => json['maturity_date'] as String?;
  int get oldInstallments => json['old_installments'] as int? ?? 0;
  String get duesFrom => json['dues_from'] as String? ?? openingDate;

  /// active | defaulted | discontinued | matured | closed
  String get status => json['status'] as String? ?? 'active';
  bool get active => json['active'] as bool? ?? true;
  bool get isBand => const ['discontinued', 'matured', 'closed'].contains(status);
  List<String> get warnings => (json['warnings'] as List?)?.map((e) => e.toString()).toList() ?? const [];

  String get baaki => _money('baaki');
  String get todayDue => _money('today_due');
  String get todayPaid => _money('today_paid');
  String get monthJama => _money('month_jama');
  String get monthYog => _money('month_yog');
  String get monthShesh => _money('month_shesh');
  String get advance => _money('advance');
  bool get allPaid => json['all_paid'] as bool? ?? false;
  String get installmentsDone => json['installments_done'] as String? ?? '';
  String get totalJama => _money('total_jama');
  String get jamaApp => _money('jama_app');
  String? get bandOn => json['band_on'] as String?;

  int get baakiPaise => Fmt.toPaise(baaki) ?? 0;
  int get advancePaise => Fmt.toPaise(advance) ?? 0;

  /// Is mahine kuch due nahi (purane khate me ye mahina "app se pehle jama" me gina gaya).
  bool get noDueThisMonth => (Fmt.toPaise(monthYog) ?? 0) == 0;
  bool get monthFull => noDueThisMonth || (Fmt.toPaise(monthShesh) ?? 0) == 0;

  /// Progress bar: is mahine ka jama / yog (0..1). Kuch due nahi = poora.
  double get monthProgress {
    final yog = Fmt.toPaise(monthYog) ?? 0;
    if (yog == 0) return 1;
    return ((Fmt.toPaise(monthJama) ?? 0) / yog).clamp(0, 1).toDouble();
  }

  String _money(String key) => (json[key] ?? '0').toString();
}
