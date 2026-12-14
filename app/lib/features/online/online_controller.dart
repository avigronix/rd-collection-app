import 'package:file_picker/file_picker.dart';
import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../models/customer.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// "Online aaya": HDFC statement upload (password ho to poochho), tabs Baaki / Juda / RD nahi, jodo / RD nahi / wapas.
/// Sirf net ke saath (server ka kaam).
class OnlineController extends GetxController {
  static const tabs = ['unknown', 'matched', 'not_rd'];

  final tab = 'unknown'.obs;
  final counts = <String, int>{'unknown': 0, 'matched': 0, 'not_rd': 0}.obs;
  final amounts = <String, String>{}.obs; // har tab ka ₹ jod (server se)
  final items = <Map<String, dynamic>>[].obs;
  final hasMore = false.obs;
  final loading = true.obs;
  final error = ''.obs;
  final days = <Map<String, dynamic>>[].obs;
  final day = RxnString(); // YYYY-MM-DD filter (null = sab din)
  final busy = false.obs; // upload / jodo chal raha
  int _page = 1;

  // chuni hui file (password dobara poochhne par wahi file)
  List<int>? _bytes;
  String? fileName;

  ApiService get _api => Get.find<ApiService>();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    error.value = '';
    try {
      await Future.wait([loadItems(), _loadCounts(), _loadDays()]);
    } on AppError catch (e) {
      error.value = e.message;
    } finally {
      loading.value = false;
    }
  }

  Future<void> loadItems({bool more = false}) async {
    _page = more ? _page + 1 : 1;
    final page = await _api.getBankTxns(tab.value, page: _page, date: day.value);
    final list = (page['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    more ? items.addAll(list) : items.assignAll(list);
    hasMore.value = page['has_next'] == true;
  }

  /// Teeno tab ki ginti + ₹ ek hi call me (beech me galat jod nahi dikhta).
  Future<void> _loadCounts() async {
    final s = await _api.getBankSummary(date: day.value);
    counts.assignAll({for (final t in tabs) t: (s[t] as Map)['count'] as int});
    amounts.assignAll({for (final t in tabs) t: (s[t] as Map)['amount'].toString()});
  }

  Future<void> _loadDays() async {
    days.assignAll((await _api.getBankDays())['items'].map<Map<String, dynamic>>((e) => Map<String, dynamic>.from(e as Map)));
  }

  Future<void> setTab(String t) async {
    tab.value = t;
    await _safe(loadItems);
  }

  Future<void> setDay(String? d) async {
    day.value = d;
    await _safe(() async {
      await loadItems();
      await _loadCounts();
    });
  }

  Future<void> _safe(Future<void> Function() f) async {
    try {
      await f();
      error.value = '';
    } on AppError catch (e) {
      error.value = e.message;
    }
  }

  // ---------------------------------------------------------------- statement upload

  /// File chuno. false = kuch nahi chuna.
  Future<bool> pickFile() async {
    final f = await FilePicker.pickFile(type: FileType.custom, allowedExtensions: const ['pdf', 'xls', 'xlsx', 'csv']);
    if (f == null) return false;
    useFile(await f.readAsBytes(), f.name);
    return true;
  }

  void useFile(List<int> bytes, String name) {
    _bytes = bytes;
    fileName = name;
  }

  /// Chuni file bhejo. Returns: summary map (ho gaya) | 'password' (password chahiye / galat) | null (galti — toast).
  Future<Object?> upload({String? password, bool savePassword = false}) async {
    if (_bytes == null || busy.value) return null;
    busy.value = true;
    try {
      final r = await _api.uploadStatement(_bytes!, fileName!, password: password, savePassword: savePassword);
      _bytes = null;
      await load();
      return r;
    } on AppError catch (e) {
      if (e.code == 'password_required') return 'password'; // nahi diya ya galat
      toast(e.message);
      return null;
    } finally {
      busy.value = false;
    }
  }

  // ---------------------------------------------------------------- jodo / RD nahi / wapas

  /// Credit customer me jodo (paisa uske khaton me purane din pehle). Returns 'reason' agar wajah chahiye.
  Future<String?> link(Map<String, dynamic> txn, int customerId, {String? reason}) =>
      _act(() => _api.linkTxn(txn['id'] as int, customerId, reason: reason));

  Future<String?> notRd(Map<String, dynamic> txn) => _act(() => _api.notRdTxn(txn['id'] as int));

  /// Wapas lo => credit "Pata karo" tab me jata hai; wahi tab khol do taaki dikhe kahan gaya.
  Future<String?> undo(Map<String, dynamic> txn, String reason, {bool forgetPayer = false}) => _act(() async {
        await _api.undoTxn(txn['id'] as int, reason, forgetPayer: forgetPayer);
        tab.value = 'unknown';
        toast(S.movedToBaaki);
      });

  Future<String?> _act(Future<void> Function() f) async {
    if (busy.value) return null;
    busy.value = true;
    try {
      await f();
      await Future.wait([loadItems(), _loadCounts(), _loadDays()]);
      return null;
    } on AppError catch (e) {
      if (e.status == 400 && e.message.contains('wajah')) return 'reason';
      toast(e.message);
      return null;
    } finally {
      busy.value = false;
    }
  }

  /// "Doosra" / "Chuno": phone ke data se account dhoondho.
  Future<List<Customer>> searchCustomers(String q) => Get.find<SyncService>().searchCustomers(q);
}
