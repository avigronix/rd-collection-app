import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../widgets/states.dart';

/// Report tab: din-wise vasooli (cash + online chart), har vasuli wala (liya, %, gaye/chhoote, haath me cash).
/// Range: 7 din / 30 din / is mahina. Net chahiye.
class ReportsController extends GetxController {
  final range = 7.obs; // 7 | 30 | 0 (= is mahina)
  final days = <Map<String, dynamic>>[].obs;
  final collectors = <Map<String, dynamic>>[].obs;
  final collectorsMore = false.obs;
  final loading = true.obs;
  final error = ''.obs;
  int _cPage = 1;

  ApiService get _api => Get.find<ApiService>();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  (String, String) get _dates {
    final to = Fmt.todayIndia();
    final from = range.value == 0 ? DateTime(to.year, to.month) : to.subtract(Duration(days: range.value - 1));
    return (Fmt.apiDate(from), Fmt.apiDate(to));
  }

  Future<void> load() async {
    error.value = '';
    final (from, to) = _dates;
    try {
      final d = await _api.report('daily', query: {'date_from': from, 'date_to': to, 'page_size': 100});
      final list = (d['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
      list.sort((a, b) => a['day'].toString().compareTo(b['day'].toString())); // chart: purana din baayein
      days.assignAll(list);
      await loadCollectors();
    } on AppError catch (e) {
      error.value = e.message;
    } finally {
      loading.value = false;
    }
  }

  Future<void> loadCollectors({bool more = false}) async {
    final (from, to) = _dates;
    _cPage = more ? _cPage + 1 : 1;
    final c = await _api.report('collectors', page: _cPage, query: {'date_from': from, 'date_to': to});
    final list = (c['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    more ? collectors.addAll(list) : collectors.assignAll(list);
    collectorsMore.value = c['has_next'] == true;
  }

  void setRange(int r) {
    range.value = r;
    load();
  }

  int _sum(String key) => days.fold(0, (s, d) => s + (Fmt.toPaise(d[key].toString()) ?? 0));
  int get cashPaise => _sum('cash');
  int get onlinePaise => _sum('online');

  /// Ek vasuli wale ka aaj ka din (kis ghar gaya, kitna, ghar se door).
  Future<List<Map<String, dynamic>>> collectorDay(int id) async {
    try {
      final r = await _api.report('collectors/$id/day', query: {'page_size': 100});
      return (r['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    } on AppError catch (e) {
      toast(e.message);
      return [];
    }
  }

  void open(String route) => Get.toNamed(route);
  void openList(String kind) => Get.toNamed(Routes.report(kind));
}
