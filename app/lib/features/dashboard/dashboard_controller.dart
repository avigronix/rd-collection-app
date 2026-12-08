import 'dart:convert';

import 'package:get/get.dart';

import '../../core/routes.dart';
import '../../models/account_choice.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/local_db.dart';
import '../../services/sync_service.dart';
import '../../widgets/app_scaffold.dart';

/// Admin Home: aaj / mahine ki vasooli, aaj ka kaam (ginti), vasuli walon ka cash.
/// Server se; bina net aakhri baar wala (phone me rakha) dikhta hai.
class DashboardController extends GetxController {
  final data = Rxn<Map<String, dynamic>>();
  final cash = <Map<String, dynamic>>[].obs;
  final error = ''.obs;
  final savedAt = Rxn<DateTime>();

  ApiService get _api => Get.find<ApiService>();
  LocalDb get _db => Get.find<LocalDb>();
  SyncService get sync => Get.find<SyncService>();

  @override
  void onInit() {
    super.onInit();
    ever(sync.changed, (_) => load());
    load();
  }

  Future<void> load() async {
    final saved = await _db.getMeta('dashboard');
    if (data.value == null && saved != null) {
      final m = Map<String, dynamic>.from(jsonDecode(saved) as Map);
      data.value = Map<String, dynamic>.from(m['data'] as Map);
      cash.assignAll((m['cash'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
      savedAt.value = DateTime.tryParse(m['at'] as String? ?? '');
    }
    try {
      final d = await _api.dashboard();
      final c = (await _api.getCash())['items'] as List;
      data.value = d;
      cash.assignAll(c.map((e) => Map<String, dynamic>.from(e as Map)));
      savedAt.value = null;
      error.value = '';
      await _db.setMeta('dashboard', jsonEncode({'data': d, 'cash': c, 'at': DateTime.now().toUtc().toIso8601String()}));
    } on AppError catch (e) {
      error.value = e.message;
    }
  }

  Future<void> refreshAll() async {
    await sync.syncQuietly();
    await load();
  }

  int count(String key) => (data.value?[key] as int?) ?? 0;

  Future<List<AccountChoice>> searchAccounts(String q) => sync.searchAccounts(q);

  Future<void> newEntry(AccountChoice c) async {
    await Get.toNamed(Routes.entryFor(c.account.id));
    load();
  }

  /// Tab badlo (1 Customer, 2 Online, 3 Message, 4 Report) ya screen kholo.
  void tab(int i) => AppScaffold.goTo(i);

  Future<void> open(String route) async {
    await Get.toNamed(route);
    load();
  }
}
