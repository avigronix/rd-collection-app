import 'package:get/get.dart';

import '../services/api_client.dart';

/// Server ki list 20-20 karke (har list API: {items, has_next}). Screen ka controller ise rakhta hai:
///   final list = ServerPager((page) => api.alerts(page: page));
class ServerPager {
  ServerPager(this.fetch);

  final Future<Map<String, dynamic>> Function(int page) fetch;

  final items = <Map<String, dynamic>>[].obs;
  final hasMore = false.obs;
  final loading = true.obs; // pehli baar
  final error = ''.obs;
  int _page = 1;
  Future<void>? _running; // ek waqt me ek hi load; doosra usi ka intezaar karta hai

  /// more=false => pehla page dobara; more=true => agla page.
  Future<void> load({bool more = false}) {
    if (_running != null) return _running!;
    if (more && !hasMore.value) return Future.value();
    return _running = _load(more).whenComplete(() => _running = null);
  }

  Future<void> _load(bool more) async {
    try {
      final page = await fetch(more ? _page + 1 : 1);
      _page = more ? _page + 1 : 1;
      final list = (page['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      more ? items.addAll(list) : items.assignAll(list);
      hasMore.value = page['has_next'] == true;
      error.value = '';
    } on AppError catch (e) {
      error.value = e.message;
    } finally {
      loading.value = false;
    }
  }
}
