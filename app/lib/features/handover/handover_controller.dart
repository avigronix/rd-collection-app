import 'package:get/get.dart';

import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../widgets/states.dart';

/// Admin: har vasuli wale ke haath ka cash + "confirm karne hain" list. Net chahiye.
class HandoverController extends GetxController {
  final cash = <Map<String, dynamic>>[].obs;
  final pending = <Map<String, dynamic>>[].obs;
  final pendingMore = false.obs;
  final cashMore = false.obs;
  final loading = true.obs;
  final error = ''.obs;
  final busy = false.obs;
  int _cashPage = 1;
  int _pendingPage = 1;

  ApiService get _api => Get.find<ApiService>();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    error.value = '';
    try {
      await Future.wait([loadCash(), loadPending()]);
    } on AppError catch (e) {
      error.value = e.message;
    } finally {
      loading.value = false;
    }
  }

  Future<void> loadCash({bool more = false}) async {
    _cashPage = more ? _cashPage + 1 : 1;
    final page = await _api.getCash(page: _cashPage);
    final items = _items(page);
    more ? cash.addAll(items) : cash.assignAll(items);
    cashMore.value = page['has_next'] == true;
  }

  Future<void> loadPending({bool more = false}) async {
    _pendingPage = more ? _pendingPage + 1 : 1;
    final page = await _api.getHandovers(page: _pendingPage, status: 'pending');
    final items = _items(page);
    more ? pending.addAll(items) : pending.assignAll(items);
    pendingMore.value = page['has_next'] == true;
  }

  /// Ek kaam chalao (confirm / reject / cash liya), phir dono list dobara.
  Future<void> _act(Future<void> Function() action) async {
    if (busy.value) return;
    busy.value = true;
    try {
      await action();
      await load();
    } on AppError catch (e) {
      toast(e.message);
    } finally {
      busy.value = false;
    }
  }

  Future<void> confirm(int id, String received) => _act(() => _api.confirmHandover(id, received));
  Future<void> reject(int id, String note) => _act(() => _api.rejectHandover(id, note));
  Future<void> takeCash(int collectorId, String amount) =>
      _act(() => _api.createHandover(amount, collectorId: collectorId));

  static List<Map<String, dynamic>> _items(Map<String, dynamic> page) =>
      (page['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
}
