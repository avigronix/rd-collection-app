import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/strings.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../widgets/states.dart';

/// "Message baaki": server ke bane message (purane pehle). Bhejo = WhatsApp/SMS app khulti hai (text bhara) +
/// server par "sent". Chhodo = "skipped". Reminder banao = baaki wale customers ke reminder.
class MessagesController extends GetxController {
  static const groups = [null, 'jama', 'reminder', 'edited', 'post_office', 'account'];

  final group = RxnString(); // null = Sab
  final counts = <String, int>{}.obs;
  final items = <Map<String, dynamic>>[].obs;
  final hasMore = false.obs;
  final loading = true.obs;
  final error = ''.obs;
  final busy = false.obs;
  int _page = 1;

  ApiService get _api => Get.find<ApiService>();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    error.value = '';
    try {
      await Future.wait([loadItems(), _loadCounts()]);
    } on AppError catch (e) {
      error.value = e.message;
    } finally {
      loading.value = false;
    }
  }

  Future<void> loadItems({bool more = false}) async {
    _page = more ? _page + 1 : 1;
    final page = await _api.getMessages(page: _page, group: group.value);
    final list = (page['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    more ? items.addAll(list) : items.assignAll(list);
    hasMore.value = page['has_next'] == true;
  }

  Future<void> _loadCounts() async {
    final c = await _api.getMessageCounts();
    counts.assignAll({for (final e in c.entries) e.key: e.value as int});
  }

  Future<void> setGroup(String? g) async {
    group.value = g;
    try {
      await loadItems();
    } on AppError catch (e) {
      toast(e.message);
    }
  }

  /// WhatsApp/SMS kholo; khul gaya => "sent" (list se hat jata hai).
  Future<void> send(Map<String, dynamic> m) async {
    final ok = await launchUrl(Uri.parse(m['link'].toString()), mode: LaunchMode.externalApplication);
    if (!ok) return toast(S.cantOpen);
    await _mark(m, sent: true);
  }

  Future<void> skip(Map<String, dynamic> m) => _mark(m, sent: false);

  Future<void> _mark(Map<String, dynamic> m, {required bool sent}) async {
    if (busy.value) return;
    busy.value = true;
    try {
      await _api.markMessage(m['id'] as int, sent: sent);
      items.removeWhere((x) => x['id'] == m['id']);
      await _loadCounts();
      if (items.isEmpty && hasMore.value) await loadItems();
    } on AppError catch (e) {
      toast(e.message);
    } finally {
      busy.value = false;
    }
  }

  Future<void> makeReminders() async {
    if (busy.value) return;
    busy.value = true;
    try {
      toast((await _api.makeReminders())['message'].toString());
      await load();
    } on AppError catch (e) {
      toast(e.message);
    } finally {
      busy.value = false;
    }
  }
}
