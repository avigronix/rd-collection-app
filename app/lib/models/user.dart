/// Login kiya hua user (server ka UserOut).
class User {
  final int id;
  final String name;
  final String mobile;
  final String role; // admin | collector | customer
  final int? customerId;
  final bool pinSet;
  final bool mustChangePassword;

  const User({
    required this.id,
    required this.name,
    required this.mobile,
    required this.role,
    this.customerId,
    this.pinSet = false,
    this.mustChangePassword = false,
  });

  bool get isAdmin => role == 'admin';
  bool get isCollector => role == 'collector';
  bool get isCustomer => role == 'customer';

  factory User.fromJson(Map<String, dynamic> j) => User(
        id: j['id'] as int,
        name: j['name'] as String,
        mobile: j['mobile'] as String,
        role: j['role'] as String,
        customerId: j['customer_id'] as int?,
        pinSet: j['pin_set'] as bool? ?? false,
        mustChangePassword: j['must_change_password'] as bool? ?? false,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'mobile': mobile,
        'role': role,
        'customer_id': customerId,
        'pin_set': pinSet,
        'must_change_password': mustChangePassword,
      };
}
