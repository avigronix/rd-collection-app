import 'dart:convert';

import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/formatters.dart';
import '../../core/server_pager.dart';
import '../../core/strings.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/report_pdf.dart';
import '../../widgets/states.dart';

/// Post Office: Ready (Agent Portal list, CSV, "Jama ho gaya" + ref no.), Kam aaya, Late (3 mahine),
/// 3 saal / maturity, Jama ho chuke (wapas). Net chahiye.
class PostOfficeController extends GetxController {
  static const tabs = ['ready', 'short', 'warnings', 'closing', 'done'];

  final tab = 'ready'.obs;
  final ready = Rxn<Map<String, dynamic>>(); // total_amount, total_fee, total, po_no_missing
  final totals = <String, int>{}.obs; // har tab ki ginti
  final items = <Map<String, dynamic>>[].obs;
  final hasMore = false.obs;
  final selected = <int>{}.obs; // Ready me chune hue rd_account_id
  final loading = true.obs;
  final error = ''.obs;
  final busy = false.obs;
  final postOffice = RxnString(); // naam se filter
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
      await loadItems();
      for (final t in tabs) {
        if (t == 'ready') continue;
        totals[t] = (await _api.poList(t))['total'] as int;
      }
    } on AppError catch (e) {
      error.value = e.message;
    } finally {
      loading.value = false;
    }
  }

  Future<void> loadItems({bool more = false}) async {
    _page = more ? _page + 1 : 1;
    final page = tab.value == 'ready'
        ? await _api.poReady(page: _page, postOffice: postOffice.value)
        : await _api.poList(tab.value, page: _page);
    final list = (page['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();
    more ? items.addAll(list) : items.assignAll(list);
    hasMore.value = page['has_next'] == true;
    totals[tab.value] = page['total'] as int;
    if (tab.value == 'ready') {
      if (!more) {
        ready.value = page;
        selected.clear();
      }
      selected.addAll(list.map((e) => e['rd_account_id'] as int)); // Ready: sab chune hue (hata sakte hain)
    }
  }

  Future<void> setTab(String t) async {
    tab.value = t;
    await _safe(loadItems);
  }

  Future<void> setPostOffice(String? name) async {
    postOffice.value = (name ?? '').trim().isEmpty ? null : name!.trim();
    if (tab.value == 'ready') await _safe(loadItems);
  }

  void toggle(int id) => selected.contains(id) ? selected.remove(id) : selected.add(id);

  List<Map<String, dynamic>> get chosen => items.where((e) => selected.contains(e['rd_account_id'])).toList();

  int get chosenPaise => chosen.fold(
      0, (s, e) => s + (Fmt.toPaise(e['amount'].toString()) ?? 0) + (Fmt.toPaise(e['default_fee'].toString()) ?? 0));

  Future<void> _safe(Future<void> Function() f) async {
    try {
      await f();
      error.value = '';
    } on AppError catch (e) {
      toast(e.message);
    }
  }

  /// Agent Portal ki CSV file share karo (WhatsApp / Drive / email ...).
  Future<void> shareCsv() async {
    if (busy.value) return;
    busy.value = true;
    try {
      final csv = await _api.poReadyCsv(postOffice: postOffice.value);
      final name = 'agent_portal_${Fmt.apiDate(Fmt.todayIndia())}.csv';
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(utf8.encode(csv), mimeType: 'text/csv', name: name)],
        fileNameOverrides: [name],
      ));
    } on AppError catch (e) {
      toast(e.message);
    } catch (_) {
      toast(S.somethingWrong);
    } finally {
      busy.value = false;
    }
  }

  /// Ready list ka PDF (Agent Portal jaise column: PO no. ke kram me).
  Future<void> sharePdf() async {
    if (busy.value) return;
    busy.value = true;
    try {
      final rows = await allPages((page) => _api.poReady(page: page, postOffice: postOffice.value));
      final r = ready.value ?? const {};
      await ReportPdf.share(
        S.poReadyPdf,
        [S.rdPoNo, S.aslaasHead, S.name, S.monthsHead, S.amountHead, S.feeHead],
        [
          for (final x in rows)
            [
              '${x['po_account_no'] ?? '-'}',
              '${x['aslaas_no'] ?? '-'}',
              '${x['customer_name'] ?? ''}',
              '${x['months_count']}',
              ReportPdf.rs(x['amount']),
              ReportPdf.rs(x['default_fee']),
            ],
        ],
        summary: '${S.amountHead}: ${ReportPdf.rs(r['total_amount'])} - ${S.feeHead}: ${ReportPdf.rs(r['total_fee'])}',
      );
    } on AppError catch (e) {
      toast(e.message);
    } catch (_) {
      toast(S.somethingWrong);
    } finally {
      busy.value = false;
    }
  }

  /// "Jama ho gaya": chune hue account + ref no. => server (message bhi banta hai).
  Future<bool> deposit(String refNo) async {
    final rows = chosen;
    if (rows.isEmpty) {
      toast(S.noneSelected);
      return false;
    }
    return _act(() async {
      await _api.poDeposit({
        'reference_no': refNo,
        'items': [
          for (final r in rows)
            {'rd_account_id': r['rd_account_id'], 'months_count': r['months_count'], 'default_fee': r['default_fee']},
        ],
      });
      toast(S.jamaDone);
    });
  }

  Future<bool> undo(Map<String, dynamic> d, String reason) => _act(() => _api.poUndo(d['id'] as int, reason));

  /// "Paisa nikal diya": Post Office se paisa nikal ke customer ko de diya => account Closed (har list se hat jaata hai).
  Future<bool> closeAccount(Map<String, dynamic> row) => _act(() async {
        await _api.updateAccount(row['rd_account_id'] as int, {'status': 'closed', 'reason': S.paidOutReason});
        toast(S.accountClosedGone);
      });

  /// Late / maturity wale customer ko message (Message baaki me banta hai).
  Future<bool> makeMessage(Map<String, dynamic> row, String type) => _act(() async {
        await _api.poMessage(row['rd_account_id'] as int, type);
        toast(S.messageMade);
      }, reload: false);

  Future<bool> _act(Future<void> Function() f, {bool reload = true}) async {
    if (busy.value) return false;
    busy.value = true;
    try {
      await f();
      if (reload) await load();
      return true;
    } on AppError catch (e) {
      toast(e.message);
      return false;
    } finally {
      busy.value = false;
    }
  }
}
