import 'api_client.dart';

/// Server ki HAR API yahan ek method hai (controller sirf inhe bulate hain; dio kahin aur nahi).
/// Har milestone me naye methods judte jayenge. List methods: page do, {items, has_next} wapas.
class ApiService {
  ApiService(this.client);

  final ApiClient client;

  // ---------------------------------------------------------------- health

  Future<Map<String, dynamic>> health() async => _map(await client.send('GET', '/api/health', noAuth: true));

  // ---------------------------------------------------------------- auth

  /// Admin/vasuli wala: password. Customer: pin.
  Future<Map<String, dynamic>> login({required String mobile, String? password, String? pin, String? deviceModel}) async =>
      _map(await client.send('POST', '/api/auth/login',
          data: {'mobile': mobile, 'password': password, 'pin': pin, 'device_model': deviceModel}, noAuth: true));

  Future<Map<String, dynamic>> me() async => _map(await client.send('GET', '/api/auth/me'));

  Future<Map<String, dynamic>> changePassword(String oldPassword, String newPassword) async =>
      _map(await client.send('POST', '/api/auth/change-password',
          data: {'old_password': oldPassword, 'new_password': newPassword}));

  Future<void> setPin(String pin, {String? oldPin}) =>
      client.send('POST', '/api/auth/set-pin', data: {'pin': pin, 'old_pin': oldPin});

  Future<void> verifyPin(String pin) => client.send('POST', '/api/auth/verify-pin', data: {'pin': pin});

  // ---------------------------------------------------------------- users (vasuli wale)

  Future<Map<String, dynamic>> getUsers({String? role, int page = 1, int pageSize = 100}) async =>
      _map(await client.send('GET', '/api/users', query: {'role': role, 'page': page, 'page_size': pageSize}));

  // ---------------------------------------------------------------- customers

  Future<Map<String, dynamic>> getCustomers({int page = 1, String? search}) async =>
      _map(await client.send('GET', '/api/customers', query: {'page': page, 'search': search}));

  /// Customer + uske RD accounts (hisaab ke saath).
  Future<Map<String, dynamic>> getCustomer(int id) async => _map(await client.send('GET', '/api/customers/$id'));

  Future<Map<String, dynamic>> createCustomer(Map<String, dynamic> body) async =>
      _map(await client.send('POST', '/api/customers', data: body));

  Future<Map<String, dynamic>> updateCustomer(int id, Map<String, dynamic> body) async =>
      _map(await client.send('PATCH', '/api/customers/$id', data: body));

  /// Ghar ki GPS (lat/lng text, 6 decimal tak).

  /// Bina login khata dekhne ka link. newLink=true => naya link, purana band.
  Future<String> shareLink(int customerId, {bool newLink = false}) async =>
      _map(await client.send('POST', '/api/customers/$customerId/share-link', query: {'new': newLink}))['url'] as String;

  // ---------------------------------------------------------------- RD accounts

  Future<Map<String, dynamic>> getAccount(int id) async => _map(await client.send('GET', '/api/accounts/$id'));

  /// Naya QR code (purana chhapa QR band). Sirf admin, jaan-boojh kar.
  /// Customer ka naya QR code (purana band). Jawab = customer detail.
  Future<Map<String, dynamic>> regenerateCustomerQr(int customerId) async =>
      _map(await client.send('POST', '/api/customers/$customerId/regenerate-qr'));

  /// Collector: customer ka mobile (sirf jab khaali ho). Jawab = customer detail.
  Future<Map<String, dynamic>> setCustomerMobile(int customerId, String mobile) async =>
      _map(await client.send('PUT', '/api/customers/$customerId/mobile', data: {'mobile': mobile}));

  Future<Map<String, dynamic>> createAccount(Map<String, dynamic> body) async =>
      _map(await client.send('POST', '/api/accounts', data: body));

  Future<Map<String, dynamic>> updateAccount(int id, Map<String, dynamic> body) async =>
      _map(await client.send('PATCH', '/api/accounts/$id', data: body));

  /// QR ka UPI link (app khud QR banati hai).
  /// Customer ka EK QR (saare khaton ka). Mobile nahi => galti "mobile daalein".
  Future<Map<String, dynamic>> getCustomerQr(int customerId, {String? amount}) async =>
      _map(await client.send('GET', '/api/customers/$customerId/qr', query: {'amount': amount}));

  /// Mahine ka calendar. month = "2026-12".
  Future<Map<String, dynamic>> getMonth(int accountId, String month) async =>
      _map(await client.send('GET', '/api/accounts/$accountId/month', query: {'m': month}));

  // ---------------------------------------------------------------- payments (entry)

  Future<Map<String, dynamic>> createPayment(Map<String, dynamic> body) async =>
      _map(await client.send('POST', '/api/payments', data: body));

  // ---------------------------------------------------------------- payers (online bhejne wale)

  Future<Map<String, dynamic>> getPayers({int? customerId, int page = 1}) async =>
      _map(await client.send('GET', '/api/payers', query: {'customer_id': customerId, 'page': page}));

  // ---------------------------------------------------------------- sync

  /// Phone ki baaki entries (max 100). Har item ka alag result: ok / error (+ retry).
  Future<Map<String, dynamic>> syncPush(Map<String, dynamic> body) async =>
      _map(await client.send('POST', '/api/sync/push', data: body, timeout: const Duration(seconds: 60)));

  Future<Map<String, dynamic>> syncPull({String? since, String? after}) async =>
      _map(await client.send('GET', '/api/sync/pull', query: {'since': since, 'after': after}));

  // ---------------------------------------------------------------- visits (A5: online diya / nahi diya)

  Future<Map<String, dynamic>> getVisits({int page = 1, String? claimStatus, String? result}) async =>
      _map(await client.send('GET', '/api/visits', query: {'page': page, 'claim_status': claimStatus, 'result': result}));

  // ---------------------------------------------------------------- handover (A5)

  /// Haath me cash: vasuli wala => sirf apna; admin => sab.
  Future<Map<String, dynamic>> getCash({int page = 1}) async =>
      _map(await client.send('GET', '/api/handovers/cash', query: {'page': page}));

  Future<Map<String, dynamic>> getHandovers({int page = 1, String? status}) async =>
      _map(await client.send('GET', '/api/handovers', query: {'page': page, 'status': status}));

  /// Vasuli wala: maango. Admin: collectorId ke saath = seedha liya (turant confirm).
  /// receivedAmount: admin ko asal me kitna mila (khaali = jitna maanga).
  Future<Map<String, dynamic>> createHandover(String amount, {String? note, int? collectorId, String? receivedAmount}) async =>
      _map(await client.send('POST', '/api/handovers',
          data: {'amount': amount, 'note': note, 'collector_id': collectorId, 'received_amount': receivedAmount}
            ..removeWhere((k, v) => v == null)));

  Future<Map<String, dynamic>> confirmHandover(int id, String receivedAmount, {String? note}) async =>
      _map(await client.send('POST', '/api/handovers/$id/confirm',
          data: {'received_amount': receivedAmount, 'admin_note': note}));

  Future<Map<String, dynamic>> rejectHandover(int id, String note) async =>
      _map(await client.send('POST', '/api/handovers/$id/reject', data: {'admin_note': note}));

  // ---------------------------------------------------------------- payments (admin: edit / delete / list)

  Future<Map<String, dynamic>> getPayments({int page = 1, int? accountId, int? customerId, String? mode,
          String? dateFrom, String? dateTo}) async =>
      _map(await client.send('GET', '/api/payments', query: {
        'page': page, 'rd_account_id': accountId, 'customer_id': customerId, 'mode': mode,
        'date_from': dateFrom, 'date_to': dateTo,
      }));

  Future<Map<String, dynamic>> getPayment(int id) async => _map(await client.send('GET', '/api/payments/$id'));

  Future<Map<String, dynamic>> editPayment(int id, Map<String, dynamic> body) async =>
      _map(await client.send('PATCH', '/api/payments/$id', data: body));

  /// Entry ki history (purani pehle).
  Future<List<Map<String, dynamic>>> paymentHistory(int id) async =>
      ((await client.send('GET', '/api/payments/$id/history')) as List)
          .map((e) => Map<String, dynamic>.from(e as Map))
          .toList();

  Future<void> deletePayment(int id, String reason) =>
      client.send('DELETE', '/api/payments/$id', query: {'reason': reason});

  // ---------------------------------------------------------------- statements + bank txns (A6)

  Future<Map<String, dynamic>> uploadStatement(List<int> bytes, String fileName,
          {String? password, bool savePassword = false}) async =>
      _map(await client.upload('/api/statements/upload', bytes: bytes, fileName: fileName,
          fields: {'password': password, 'save_password': '$savePassword'}));

  Future<Map<String, dynamic>> getStatements({int page = 1}) async =>
      _map(await client.send('GET', '/api/statements', query: {'page': page}));

  /// tab: unknown (Pehchaan baaki) | matched (Juda) | not_rd (RD nahi)
  Future<Map<String, dynamic>> getBankTxns(String tab, {int page = 1, String? date}) async =>
      _map(await client.send('GET', '/api/bank-txns', query: {'tab': tab, 'page': page, 'txn_date': date}));

  /// Teeno tab ki ginti + ₹: {unknown: {count, amount}, matched: ..., not_rd: ...}
  Future<Map<String, dynamic>> getBankSummary({String? date}) async =>
      _map(await client.send('GET', '/api/bank-txns/summary', query: {'txn_date': date}));

  Future<Map<String, dynamic>> getBankDays({int page = 1}) async =>
      _map(await client.send('GET', '/api/bank-txns/days', query: {'page': page}));

  Future<Map<String, dynamic>> linkTxn(int id, int customerId, {bool savePayer = true, String? reason}) async =>
      _map(await client.send('POST', '/api/bank-txns/$id/link',
          data: {'customer_id': customerId, 'save_payer': savePayer, 'reason': reason}));

  Future<Map<String, dynamic>> notRdTxn(int id) async =>
      _map(await client.send('POST', '/api/bank-txns/$id/not-rd'));

  /// Galat juda payer hatao (agli baar us payer ka paisa "Pehchaan baaki" me aayega).
  Future<void> forgetPayer(int payerId) => client.send('DELETE', '/api/payers/$payerId');

  Future<Map<String, dynamic>> undoTxn(int id, String reason, {bool forgetPayer = false}) async =>
      _map(await client.send('POST', '/api/bank-txns/$id/undo', data: {'reason': reason, 'forget_payer': forgetPayer}));

  Future<Map<String, dynamic>> getAccounts({int page = 1, String? search, int? customerId}) async =>
      _map(await client.send('GET', '/api/accounts', query: {'page': page, 'search': search, 'customer_id': customerId}));

  // ---------------------------------------------------------------- messages (A7)

  Future<Map<String, dynamic>> getMessages({int page = 1, String status = 'pending', String? group}) async =>
      _map(await client.send('GET', '/api/messages', query: {'page': page, 'status': status, 'group': group}));

  Future<Map<String, dynamic>> getMessageCounts() async => _map(await client.send('GET', '/api/messages/counts'));

  Future<void> markMessage(int id, {required bool sent}) =>
      client.send('POST', '/api/messages/$id/${sent ? 'sent' : 'skip'}');

  Future<Map<String, dynamic>> makeReminders() async => _map(await client.send('POST', '/api/messages/reminders'));

  // ---------------------------------------------------------------- customer app (A8)

  Future<Map<String, dynamic>> myInfo() async => _map(await client.send('GET', '/api/me'));

  Future<Map<String, dynamic>> myMonth(int accountId, String month) async =>
      _map(await client.send('GET', '/api/me/accounts/$accountId/month', query: {'m': month}));

  Future<Map<String, dynamic>> myQr() async => _map(await client.send('GET', '/api/me/qr'));

  Future<Map<String, dynamic>> myPayments({int page = 1, int? accountId}) async =>
      _map(await client.send('GET', '/api/me/payments', query: {'page': page, 'rd_account_id': accountId}));

  Future<Map<String, dynamic>> myComplaints({int page = 1}) async =>
      _map(await client.send('GET', '/api/me/complaints', query: {'page': page}));

  Future<Map<String, dynamic>> newComplaint(String text, {int? paymentId}) async =>
      _map(await client.send('POST', '/api/me/complaints', data: {'text': text, 'payment_id': paymentId}));

  /// Admin: shikayat list + jawab.
  Future<Map<String, dynamic>> getComplaints({int page = 1, String status = 'open'}) async =>
      _map(await client.send('GET', '/api/complaints', query: {'page': page, 'status': status}));

  Future<Map<String, dynamic>> resolveComplaint(int id, String reply) async =>
      _map(await client.send('POST', '/api/complaints/$id/resolve', data: {'reply': reply}));

  /// Customer ka login PIN (admin set karta hai).
  Future<void> setCustomerPin(int customerId, String pin) =>
      client.send('POST', '/api/customers/$customerId/pin', data: {'pin': pin});

  // ---------------------------------------------------------------- post office (A9)

  Future<Map<String, dynamic>> poReady({int page = 1, String? postOffice}) async =>
      _map(await client.send('GET', '/api/post-office/ready', query: {'page': page, 'post_office': postOffice}));

  /// Agent Portal ki CSV file (text).
  Future<String> poReadyCsv({String? postOffice}) async =>
      (await client.send('GET', '/api/post-office/ready', query: {'format': 'csv', 'post_office': postOffice})).toString();

  Future<Map<String, dynamic>> poList(String kind, {int page = 1}) async =>
      _map(await client.send('GET', '/api/post-office/$kind', query: {'page': page})); // short|warnings|closing|done

  /// ₹20,000 split ke liye khate (agli baaki kisht + sujhaye mahine).
  Future<Map<String, dynamic>> poSplitList({int page = 1}) async =>
      _map(await client.send('GET', '/api/post-office/split-list', query: {'page': page, 'page_size': 100}));

  /// Chune khate => group (har group muldhan <= ₹20,000). Kuch save nahi hota.
  Future<Map<String, dynamic>> poSplit(List<Map<String, dynamic>> items) async =>
      _map(await client.send('POST', '/api/post-office/split', data: {'items': items}));

  Future<Map<String, dynamic>> poDeposit(Map<String, dynamic> body) async =>
      _map(await client.send('POST', '/api/post-office/deposit', data: body));

  Future<void> poUndo(int scheduleId, String reason) =>
      client.send('DELETE', '/api/post-office/done/$scheduleId', query: {'reason': reason});

  Future<Map<String, dynamic>> poMessage(int accountId, String type) async =>
      _map(await client.send('POST', '/api/post-office/message', data: {'rd_account_id': accountId, 'type': type}));

  // ---------------------------------------------------------------- reports + alerts (A9)

  Future<Map<String, dynamic>> dashboard() async => _map(await client.send('GET', '/api/reports/dashboard'));

  Future<Map<String, dynamic>> report(String kind, {int page = 1, Map<String, dynamic>? query}) async =>
      _map(await client.send('GET', '/api/reports/$kind', query: {'page': page, ...?query}));

  Future<Map<String, dynamic>> alerts({int page = 1, String? flag}) async =>
      _map(await client.send('GET', '/api/alerts', query: {'page': page, 'flag': flag}));

  // ---------------------------------------------------------------- vasuli wale (A9)

  Future<Map<String, dynamic>> createCollector(String name, String mobile, String password) async =>
      _map(await client.send('POST', '/api/users', data: {'name': name, 'mobile': mobile, 'password': password}));

  Future<void> setUserBlocked(int id, bool blocked) =>
      client.send('POST', '/api/users/$id/${blocked ? 'block' : 'unblock'}');

  Future<void> resetPassword(int id, String password) =>
      client.send('POST', '/api/users/$id/reset-password', data: {'password': password});





  // ---------------------------------------------------------------- settings (A9)

  Future<Map<String, dynamic>> getSettings() async => _map(await client.send('GET', '/api/settings'));

  Future<Map<String, dynamic>> saveSettings(Map<String, dynamic> body) async =>
      _map(await client.send('PATCH', '/api/settings', data: body));

  // ---------------------------------------------------------------- helpers

  static Map<String, dynamic> _map(dynamic data) => Map<String, dynamic>.from(data as Map);
}
