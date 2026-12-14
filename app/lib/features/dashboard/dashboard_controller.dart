import 'dart:convert';

import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../models/customer.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/local_db.dart';
import '../../services/sync_service.dart';
import '../../widgets/app_scaffold.dart';
import '../../widgets/states.dart';

/// Admin Home: aaj / mahine ki vasooli, aaj ka kaam (ginti), vasuli walon ka cash.
/// Server se; bina net aakhri baar wala (phone me rakha) dikhta hai.
class DashboardController extends GetxController {
  final data = Rxn<Map<String, dynamic>>();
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
      savedAt.value = DateTime.tryParse(m['at'] as String? ?? '');
    }
    try {
      final d = await _api.dashboard();
      data.value = d;
      savedAt.value = null;
      error.value = '';
      await _db.setMeta('dashboard', jsonEncode({'data': d, 'at': DateTime.now().toUtc().toIso8601String()}));
    } on AppError catch (e) {
      error.value = e.message;
    }
  }

  Future<void> refreshAll() async {
    await sync.syncQuietly();
    await load();
  }

  int count(String key) => (data.value?[key] as int?) ?? 0;

  /// Aaj har collector: laya / mila / farak / haath me (dashboard ke saath aata hai).
  List<Map<String, dynamic>> get collectors =>
      ((data.value?['collectors'] as List?) ?? const []).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  /// Admin ne collector se cash le liya (seedha confirm): kitna maanga (haath me) aur kitna asal me mila.
  Future<void> cashReceived(Map<String, dynamic> c, String received) async {
    try {
      final asked = '${c['cash_in_hand']}';
      await _api.createHandover((Fmt.toPaise(asked) ?? 0) > 0 ? asked : received,
          collectorId: c['collector_id'] as int, receivedAmount: received);
      toast(S.cashMilaDone);
      await load();
    } on AppError catch (e) {
      toast(e.message);
    }
  }

  Future<List<Customer>> searchCustomers(String q) => sync.searchCustomers(q);

  Future<void> newEntry(Customer c) async {
    await Get.toNamed(Routes.entryFor(c.id));
    load();
  }

  /// Tab badlo (1 Customer, 2 Online, 3 Message, 4 Report) ya screen kholo.
  void tab(int i) => AppScaffold.goTo(i);

  Future<void> open(String route) async {
    await Get.toNamed(route);
    load();
  }
}
