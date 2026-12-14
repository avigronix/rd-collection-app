import 'dart:typed_data';

import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/formatters.dart';
import '../../core/server_pager.dart';
import '../../core/strings.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/report_pdf.dart';
import '../../widgets/states.dart';

/// Post Office ₹20,000 split (Agent Portal ek baar me muldhan ₹20,000 tak leta hai).
/// 1) Saare khate (PO no. wale) — default sab tick; jo is baar nahi dena unka tick hatao.
/// 2) Purane (overdue) khate me "kitne mahine" badal sakte hain. Advance mahine / rebate nahi.
/// 3) "Split karo" => server group banata hai (muldhan <= 20,000; default fee upar ja sakti hai).
///    Ek hi khate ka muldhan 20,000 se zyada => saaf galti, aage nahi badhte.
/// 4) Har group: PDF / Excel (CSV) phone par, portal par jama karke ref no. => "Jama" (deposit) save.
class PoSplitController extends GetxController {
  final rows = <Map<String, dynamic>>[].obs;
  final ticked = <int>{}.obs;
  final months = <int, int>{}.obs; // rd_account_id => mahine
  final loading = true.obs;
  final busy = false.obs;
  final error = ''.obs;
  final result = Rxn<Map<String, dynamic>>(); // split ka jawab (groups)
  final savedRefs = <int, String>{}.obs; // group no => ref no (jama ho gaya)

  ApiService get _api => Get.find<ApiService>();

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    loading.value = true;
    error.value = '';
    try {
      final list = await allPages((p) => _api.poSplitList(page: p));
      rows.assignAll(list);
      ticked
        ..clear()
        ..addAll(list.map((r) => r['rd_account_id'] as int));
      months
        ..clear()
        ..addAll({for (final r in list) r['rd_account_id'] as int: r['months'] as int});
    } on AppError catch (e) {
      error.value = e.message;
    } finally {
      loading.value = false;
    }
  }

  void toggle(int id) {
    ticked.contains(id) ? ticked.remove(id) : ticked.add(id);
    result.value = null;
  }

  void setMonths(int id, int n) {
    if (n < 1 || n > 12) return;
    months[id] = n;
    result.value = null;
  }

  /// Chune khaton ka muldhan (mahine x kisht) — paise me.
  int get chosenTotal => rows
      .where((r) => ticked.contains(r['rd_account_id']))
      .fold(0, (s, r) => s + (Fmt.toPaise('${r['monthly_amount']}') ?? 0) * (months[r['rd_account_id']] ?? 1));

  Future<void> split() async {
    if (busy.value || ticked.isEmpty) return;
    busy.value = true;
    error.value = '';
    try {
      result.value = await _api.poSplit([
        for (final r in rows)
          if (ticked.contains(r['rd_account_id']))
            {'rd_account_id': r['rd_account_id'], 'months': months[r['rd_account_id']] ?? 1},
      ]);
      savedRefs.clear();
    } on AppError catch (e) {
      error.value = e.message; // jaise "In khaton ka muldhan ₹20,000 se zyada hai — mahine kam karein: ..."
    } finally {
      busy.value = false;
    }
  }

  List<Map<String, dynamic>> get groups => ((result.value?['groups'] as List?) ?? const [])
      .map((e) => Map<String, dynamic>.from(e as Map))
      .toList();

  static List<Map<String, dynamic>> itemsOf(Map<String, dynamic> g) =>
      (g['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)).toList();

  static const _headers = ['PO account no.', 'ASLAAS no.', 'Naam', 'Mahine', 'Muldhan', 'Default fee'];

  static List<List<String>> _table(Map<String, dynamic> g, String Function(Object?) rs) => [
        for (final i in itemsOf(g))
          ['${i['po_account_no']}', '${i['aslaas_no'] ?? ''}', '${i['customer_name']}', '${i['months']}', rs(i['amount']),
            rs(i['default_fee'])],
      ];

  String _title(Map<String, dynamic> g) => S.splitGroupTitle(g['no'] as int);

  Future<void> sharePdf(Map<String, dynamic> g) async {
    try {
      await ReportPdf.share(_title(g), _headers, _table(g, ReportPdf.rs),
          summary: S.splitGroupSummary(ReportPdf.rs(g['amount']), ReportPdf.rs(g['default_fee']), ReportPdf.rs(g['total'])));
    } catch (_) {
      toast(S.somethingWrong);
    }
  }

  /// Excel me khulne wali CSV (naya package nahi chahiye).
  Future<void> shareExcel(Map<String, dynamic> g) async {
    String cell(String v) => v.contains(',') ? '"$v"' : v;
    final lines = [
      _headers.join(','),
      for (final row in _table(g, (v) => '$v')) row.map(cell).join(','),
    ];
    final name = 'po_group_${g['no']}_${Fmt.apiDate(Fmt.todayIndia())}.csv';
    try {
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(Uint8List.fromList(lines.join('\n').codeUnits), mimeType: 'text/csv', name: name)],
        fileNameOverrides: [name],
      ));
    } catch (_) {
      toast(S.somethingWrong);
    }
  }

  /// Portal par jama karke mila ref no. => is group ke khate "Jama" (Post Office jama + customer message).
  Future<void> saveRef(Map<String, dynamic> g, String ref) async {
    if (busy.value) return;
    busy.value = true;
    try {
      await _api.poDeposit({
        'reference_no': ref,
        'items': [
          for (final i in itemsOf(g)) {'rd_account_id': i['rd_account_id'], 'months_count': i['months']},
        ],
      });
      savedRefs[g['no'] as int] = ref;
      toast(S.splitRefSaved);
    } on AppError catch (e) {
      toast(e.message);
    } finally {
      busy.value = false;
    }
  }
}
