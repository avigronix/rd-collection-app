import 'dart:convert';

import 'package:get/get.dart';

import '../../core/config.dart';
import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../models/payment.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/local_db.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// Vasuli wale ka "Hisaab": aaj liya (phone se), haath me cash (server; bina net aakhri baar wala),
/// admin ko cash dena (net chahiye), cash diye ki list, meri entries (sync baaki chip ke saath).
class HisaabController extends GetxController {
  final todayCashPaise = 0.obs;
  final unsyncedCashPaise = 0.obs;
  final cash = Rxn<Map<String, dynamic>>(); // server: today_cash, cash_in_hand, pending_handover ...
  final cashError = ''.obs;
  final handovers = <Map<String, dynamic>>[].obs;
  final handoversMore = false.obs;
  int _hPage = 1;
  final entries = <Payment>[].obs;
  final entriesMore = false.obs;
  final loaded = false.obs;
  final sending = false.obs;

  ApiService get _api => Get.find<ApiService>();
  LocalDb get _db => Get.find<LocalDb>();
  SyncService get _sync => Get.find<SyncService>();
  int? get _me => Get.find<AuthService>().user.value?.id;

  @override
  void onInit() {
    super.onInit();
    ever(_sync.changed, (_) => load());
    load();
  }

  /// Pehle phone ka (turant), phir server ka.
  Future<void> load() async {
    await _localTotals();
    await loadEntries();
    final saved = await _db.getMeta('my_cash');
    if (saved != null) cash.value = Map<String, dynamic>.from(jsonDecode(saved) as Map);
    loaded.value = true;
    await _server();
  }

  /// Meri cash entries: server ne collected_by = mujhe bataya, ya isi phone par bani (sync baaki).
  bool _mine(Payment p) => !p.synced || p.json['collected_by'] == _me;

  Future<void> _localTotals() async {
    final today = Fmt.apiDate(Fmt.todayIndia());
    final rows = (await _db.query('payments', where: 'received_on = ?', args: [today])).map(Payment.fromDb);
    todayCashPaise.value =
        rows.where((p) => _mine(p) && !p.isOnline).fold(0, (s, p) => s + (Fmt.toPaise(p.amount) ?? 0));
    final unsynced = (await _db.query('payments', where: 'synced = 0')).map(Payment.fromDb);
    unsyncedCashPaise.value = unsynced.where((p) => !p.isOnline).fold(0, (s, p) => s + (Fmt.toPaise(p.amount) ?? 0));
  }

  Future<void> loadEntries({bool more = false}) async {
    final rows = await _db.query('payments',
        orderBy: 'synced ASC, received_on DESC, id DESC',
        limit: Config.pageSize * 3 + 1,
        offset: more ? entries.length : 0);
    // sirf apni (admin ki li hui isi customer ki entry yahan nahi)
    final mine = rows.map(Payment.fromDb).where(_mine).take(Config.pageSize).toList();
    entriesMore.value = rows.length > Config.pageSize * 3;
    more ? entries.addAll(mine) : entries.assignAll(mine);
  }

  Future<void> _server() async {
    try {
      final page = await _api.getCash();
      final items = (page['items'] as List).cast<Map>();
      if (items.isNotEmpty) {
        cash.value = Map<String, dynamic>.from(items.first);
        await _db.setMeta('my_cash', jsonEncode(cash.value));
      }
      cashError.value = '';
      await loadHandovers();
    } on AppError catch (e) {
      cashError.value = e.message;
    }
  }

  Future<void> loadHandovers({bool more = false}) async {
    _hPage = more ? _hPage + 1 : 1;
    final page = await _api.getHandovers(page: _hPage);
    final items = (page['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    more ? handovers.addAll(items) : handovers.assignAll(items);
    handoversMore.value = page['has_next'] == true;
  }

  Future<void> refreshAll() async {
    try {
      await _sync.syncNow();
    } on AppError catch (e) {
      toast(e.message);
    }
    await load();
  }

  /// Haath ka cash (sync baaki entry bhi jodo — wo bhi vasuli wale ke paas hai).
  int get cashInHandPaise =>
      (Fmt.toPaise(cash.value?['cash_in_hand']?.toString() ?? '0') ?? 0) + unsyncedCashPaise.value;

  /// Admin ko cash diya: net chahiye (owner ka faisla). Admin confirm karega.
  Future<bool> askHandover(String amount, String? note) async {
    if (sending.value) return false;
    sending.value = true;
    try {
      await _api.createHandover(amount, note: note);
      toast(S.handoverSent);
      await _server();
      return true;
    } on AppError catch (e) {
      toast(e.isOffline ? S.handoverNeedsNet : e.message);
      return false;
    } finally {
      sending.value = false;
    }
  }
}
