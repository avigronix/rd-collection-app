import 'dart:convert';

import '../core/formatters.dart';

/// Ek entry (cash/online). Server se aayi (synced) ya phone me bani (sync baaki — A3/A4).
class Payment {
  Payment(this.json, {this.synced = true});

  final Map<String, dynamic> json;
  final bool synced;

  factory Payment.fromJson(Map<String, dynamic> j) => Payment(j);
  factory Payment.fromDb(Map<String, Object?> row) =>
      Payment(Map<String, dynamic>.from(jsonDecode(row['json'] as String) as Map), synced: row['synced'] == 1);

  Map<String, dynamic> toJson() => json;
  Map<String, Object?> toDb() => {
        'client_id': clientId,
        'id': json['id'],
        'rd_account_id': rdAccountId,
        'customer_id': json['customer_id'],
        'received_on': receivedOn,
        'synced': synced ? 1 : 0,
        'json': jsonEncode(json),
      };

  String get clientId => json['client_id'].toString();
  int? get rdAccountId => json['rd_account_id'] as int?; // purani entry; nayi entry customer ki hoti hai
  int? get customerId => json['customer_id'] as int?;
  String? get editedAt => json['edited_at'] as String?;
  List<Map<String, dynamic>> get allocations =>
      (json['allocations'] as List? ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();
  String get amount => (json['amount'] ?? '0').toString();
  String get mode => json['mode'] as String? ?? 'cash';
  bool get isOnline => mode == 'online';
  String get receivedOn => json['received_on'] as String? ?? '';
  String? get collectorName => json['collector_name'] as String?;
  String? get receiptNo => json['receipt_no'] as String?;
  bool get edited => json['edited'] as bool? ?? false;
  bool get active => json['active'] as bool? ?? true;
  String? get note => json['note'] as String?;
  String? get paidByName => json['paid_by_name'] as String?; // parivaar: kisne diya (null = customer khud)

  /// Is entry ka kitna is khate me gaya (paise). Server/phone ne hissa na bataya ho (purani entry) => null.
  int? shareFor(int accountId) {
    final shares = json['shares'];
    if (shares is! Map || shares.isEmpty) return null;
    final v = shares['$accountId'];
    return v == null ? 0 : Fmt.toPaise('$v') ?? 0;
  }
}
