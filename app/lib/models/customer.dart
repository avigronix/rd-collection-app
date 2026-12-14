import 'dart:convert';

/// Customer (server ka json jaisa ka taisa `json` column me; kuch field alag column me search ke liye).
class Customer {
  Customer(this.json);

  final Map<String, dynamic> json;

  factory Customer.fromJson(Map<String, dynamic> j) => Customer(j);
  factory Customer.fromDb(Map<String, Object?> row) =>
      Customer(Map<String, dynamic>.from(jsonDecode(row['json'] as String) as Map));

  Map<String, dynamic> toJson() => json;
  Map<String, Object?> toDb() => {
        'id': id,
        'name': name,
        'mobile': mobile,
        'village': village,
        'collector_id': collectorId,
        'active': active ? 1 : 0,
        'json': jsonEncode(json),
      };

  int get id => json['id'] as int;
  String get name => json['name'] as String? ?? '';
  String get mobile => json['mobile'] as String? ?? '';
  String? get village => json['village'] as String?;
  String? get address => json['address'] as String?;
  String? get dob => json['dob'] as String?; // YYYY-MM-DD (janm tithi)

  /// List me mobile ke saath pata (pehli line) — gaon ab nahi rakhte.
  String get shortLine => [mobileText, if ((address ?? '').trim().isNotEmpty) address!.trim().split('\n').first]
      .join(' · ');
  bool get hasMobile => mobile.length == 10;

  /// Customer ka ek QR code (sab khaton ke liye). Mobile nahi => abhi QR nahi.
  String get qrCode => json['qr_code'] as String? ?? '';

  /// Phone par bina net bana customer: server id milne tak id ulta (minus) aur client_id se pehchaan.
  String? get clientId => json['client_id']?.toString();
  bool get localOnly => id < 0;
  String? get aadhaarLast4 => json['aadhaar_last4'] as String?;
  int? get collectorId => json['collector_id'] as int?;
  String? get collectorName => json['collector_name'] as String?;
  String get messageChannel => json['message_channel'] as String? ?? 'whatsapp';
  String? get rdPassbookWith => json['rd_passbook_with'] as String?;
  String? get sbStatus => json['sb_status'] as String?;
  String? get sbAccountNo => json['sb_account_no'] as String?;
  String? get sbPassbookWith => json['sb_passbook_with'] as String?;
  String? get notes => json['notes'] as String?;
  bool get active => json['active'] as bool? ?? true;
  bool get loginEnabled => json['login_enabled'] as bool? ?? false;

  /// "Ramesh Kumar" => "RK".
  String get initials {
    final parts = name.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return '?';
    return (parts.first[0] + (parts.length > 1 ? parts.last[0] : '')).toUpperCase();
  }

  /// "98765 43221".
  String get mobileText => mobile.length == 10 ? '${mobile.substring(0, 5)} ${mobile.substring(5)}' : mobile;
}
