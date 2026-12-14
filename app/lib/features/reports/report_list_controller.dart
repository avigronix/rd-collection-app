import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../core/server_pager.dart';
import '../../core/strings.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/report_pdf.dart';
import '../../widgets/states.dart';

/// Ek report ki list: baaki (late / baaki wale), monthly (aaya vs aana tha), growth, khata (RD/SB khula ya baaki),
/// audit log. Audit ke alawa sabki PDF.
class ReportListController extends GetxController {
  final String kind = Get.parameters['kind'] ?? 'baaki';
  final state = 'pending'.obs; // khata: pending | opened
  final busy = false.obs;
  late final list = ServerPager((page) => _fetch(page));

  ApiService get _api => Get.find<ApiService>();

  bool get hasPdf => kind != 'audit';

  Future<Map<String, dynamic>> _fetch(int page) =>
      _api.report(kind, page: page, query: kind == 'khata' ? {'state': state.value} : null);

  @override
  void onInit() {
    super.onInit();
    list.load();
  }

  void setState(String s) {
    state.value = s;
    list.loading.value = true;
    list.load();
  }

  void openCustomer(int id) => Get.toNamed(Routes.customer(id));

  /// Poori list (saare page) => PDF => share.
  Future<void> sharePdf(String title) async {
    if (busy.value) return;
    busy.value = true;
    try {
      final rows = await allPages(_fetch);
      final (headers, data) = pdfTable(kind, rows);
      await ReportPdf.share(kind == 'khata' ? '$title - ${state.value == 'opened' ? S.khataOpened : S.khataPending}' : title,
          headers, data);
    } on AppError catch (e) {
      toast(e.message);
    } catch (_) {
      toast(S.somethingWrong);
    } finally {
      busy.value = false;
    }
  }

  /// Har report ke PDF columns.
  static (List<String>, List<List<String>>) pdfTable(String kind, List<Map<String, dynamic>> rows) {
    String rs(Object? v) => ReportPdf.rs(v);
    String month(Object? m) => Fmt.monthLabel(DateTime.parse('$m-01'));
    return switch (kind) {
      'baaki' => (
          [S.name, S.mobileShort, S.codeShort, S.lateMonths, S.baakiHead],
          [for (final r in rows) ['${r['customer_name']}', '${r['mobile'] ?? '-'}', '${r['qr_code'] ?? '-'}', '${r['late_streak']}', rs(r['baaki'])]],
        ),
      'new-accounts' => (
          [S.name, S.codeShort, S.openingDate, S.monthly, S.openedByHead],
          [
            for (final r in rows)
              ['${r['customer_name']}', '${r['label']}', Fmt.date(r['opening_date']), rs(r['monthly_amount']), '${r['created_by_name'] ?? '-'}'],
          ],
        ),
      'monthly' => (
          [S.monthHead, S.cash, S.online, S.yog, S.expectedHead],
          [for (final r in rows) [month(r['month']), rs(r['cash']), rs(r['online']), rs(r['total']), rs(r['expected'])]],
        ),
      'growth' => (
          [S.monthHead, S.newAccountsHead, S.newCustomersHead, S.runningHead, S.targetHead],
          [
            for (final r in rows)
              [month(r['month']), '${r['new_accounts']}', '${r['new_customers']}', '${r['running_accounts']}', rs(r['monthly_target'])],
          ],
        ),
      _ => (
          [S.name, S.mobileShort, S.codeShort, S.rdPoNo, S.sbNo, S.khulnaBaaki, S.passbooksHead],
          [
            for (final r in rows)
              [
                '${r['customer_name']}',
                '${r['mobile'] ?? '-'}',
                '${r['qr_code'] ?? '-'}',
                '${r['po_account_no'] ?? '-'}',
                '${r['sb_account_no'] ?? '-'}',
                (r['missing'] as List).isEmpty ? '-' : (r['missing'] as List).join(', '),
                'RD: ${r['rd_passbook_with'] ?? '-'} / SB: ${r['sb_passbook_with'] ?? '-'}',
              ],
          ],
        ),
    };
  }
}
