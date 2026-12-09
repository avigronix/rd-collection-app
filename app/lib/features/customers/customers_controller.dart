import 'package:get/get.dart';

import '../../core/config.dart';
import '../../core/routes.dart';
import '../../core/ui.dart';
import '../../models/customer.dart';
import '../../models/rd_account.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';
import '../../services/local_db.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// List ki ek row: customer + kitne RD + kul baaki (paise).
class CustomerRow {
  const CustomerRow(this.customer, this.accounts, this.baakiPaise);

  final Customer customer;
  final int accounts;
  final int baakiPaise;
}

/// Customer list: phone ke data se turant (offline bhi), search 300 ms ruk kar, 20-20 karke.
class CustomersController extends GetxController {
  final search = TextEditingController();
  final query = ''.obs;
  final rows = <CustomerRow>[].obs;
  final hasMore = false.obs;
  final loaded = false.obs;
  bool _loadingMore = false;

  LocalDb get _db => Get.find<LocalDb>();
  SyncService get sync => Get.find<SyncService>();
  bool get isAdmin => Get.find<AuthService>().user.value?.isAdmin ?? false;

  @override
  void onInit() {
    super.onInit();
    debounce(query, (_) => load(), time: Config.searchDebounce);
    ever(sync.changed, (_) => load());
    load();
  }

  static const _sql = '''
    SELECT c.json, COUNT(a.id) AS n, COALESCE(SUM(a.baaki_paise), 0) AS baaki
    FROM customers c LEFT JOIN rd_accounts a ON a.customer_id = c.id
    WHERE c.name LIKE ? OR c.mobile LIKE ? OR c.village LIKE ?
    GROUP BY c.id ORDER BY c.name COLLATE NOCASE LIMIT ? OFFSET ?''';

  /// more=false => pehle 20 (naya search); more=true => agle 20.
  Future<void> load({bool more = false}) async {
    if (more && (_loadingMore || !hasMore.value)) return;
    _loadingMore = more;
    final q = query.value.trim();
    final like = '%$q%';
    final mobileLike = '%${q.replaceAll(RegExp(r'\s'), '')}%';
    final result = await _db.rawQuery(_sql, [like, mobileLike, like, Config.pageSize + 1, more ? rows.length : 0]);
    final page = [
      for (final r in result.take(Config.pageSize))
        CustomerRow(Customer.fromDb(r), r['n'] as int, r['baaki'] as int),
    ];
    hasMore.value = result.length > Config.pageSize;
    more ? rows.addAll(page) : rows.assignAll(page);
    loaded.value = true;
    _loadingMore = false;
  }

  /// Neeche kheencho => server se naya data.
  Future<void> refreshFromServer() async {
    try {
      await sync.syncNow();
    } on AppError catch (e) {
      toast(e.message);
    }
  }

  Future<void> open(Customer c) async {
    await Get.toNamed(Routes.customer(c.id));
    load();
  }

  /// "+ Entry" ke liye is customer ke account (phone ke data se). Collector ko band account nahi.
  Future<List<RdAccount>> entryAccounts(Customer c) async {
    final rows = await _db.query('rd_accounts', where: 'customer_id = ?', args: [c.id], orderBy: 'serial_no');
    final list = rows.map(RdAccount.fromDb).toList();
    return isAdmin ? list : list.where((a) => !a.isBand).toList();
  }

  Future<void> newEntry(RdAccount a) async {
    await Get.toNamed(Routes.entryFor(a.id));
    load();
  }

  Future<void> addNew() async {
    await Get.toNamed(Routes.customerForm);
    load();
  }

  @override
  void onClose() {
    search.dispose();
    super.onClose();
  }
}
