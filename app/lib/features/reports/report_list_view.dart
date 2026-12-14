import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/pager_list.dart';
import '../../widgets/states.dart';
import 'report_list_controller.dart';

/// Report ki list (kind ke hisaab se line).
class ReportListView extends GetView<ReportListController> {
  const ReportListView({super.key});

  static const _titles = {
    'baaki': S.baakiWale,
    'monthly': S.monthlyReport,
    'growth': S.growthReport,
    'khata': S.khataReport,
    'audit': S.auditLog,
    'new-accounts': S.newAccountsMonth,
  };

  String get _title => _titles[controller.kind] ?? S.reportTitle;

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(_title), actions: [
          if (controller.hasPdf)
            Obx(() => TextButton.icon(
                  key: const ValueKey('report-pdf'),
                  onPressed: controller.busy.value ? null : () => controller.sharePdf(_title),
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  label: const Text(S.pdf),
                )),
        ]),
        body: PagerList(
          pager: controller.list,
          empty: S.nothingHere,
          header: controller.kind == 'khata'
              ? Obx(() => SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: 'pending', label: Text(S.khataPending)),
                      ButtonSegment(value: 'opened', label: Text(S.khataOpened)),
                    ],
                    selected: {controller.state.value},
                    onSelectionChanged: (s) => controller.setState(s.first),
                  ))
              : null,
          itemBuilder: (c, r) => Card(child: _row(r)),
        ),
      );

  Widget _month(Object? m) => Text(Fmt.monthLabel(DateTime.parse('$m-01')), style: const TextStyle(fontWeight: FontWeight.w700));

  Widget _row(Map<String, dynamic> r) => switch (controller.kind) {
        'baaki' => ListTile(
            title: Text([r['customer_name'], ?r['qr_code']].join(' · ')),
            subtitle: Text([
              ?r['mobile'],
              if ((r['late_streak'] as int? ?? 0) > 0) S.lateStreak(r['late_streak'] as int),
            ].join(' · ')),
            trailing: Text(S.baaki(Fmt.rupees(r['baaki'].toString())),
                style: const TextStyle(color: AppColors.dangerText, fontWeight: FontWeight.w700)),
            onTap: () => controller.openCustomer(r['customer_id'] as int),
          ),
        'monthly' => ListTile(
            title: _month(r['month']),
            subtitle: Text('${S.cashAmt(Fmt.rupees(r['cash'].toString()))} · ${S.onlineAmt(Fmt.rupees(r['online'].toString()))}'),
            trailing: Text(S.expectedVs(Fmt.rupees(r['total'].toString()), Fmt.rupees(r['expected'].toString()))),
          ),
        'growth' => ListTile(
            title: _month(r['month']),
            subtitle: Text(S.growthLine(r['new_accounts'] as int, r['new_customers'] as int, r['running_accounts'] as int)),
            trailing: Text(Fmt.rupees(r['monthly_target'].toString()), style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        'khata' => ListTile(
            title: Text([r['customer_name'], ?r['qr_code']].join(' · ')),
            subtitle: Text([
              ?r['mobile'],
              if (r['po_account_no'] != null) 'RD ${r['po_account_no']}',
              if (r['sb_account_no'] != null) 'SB ${r['sb_account_no']}',
            ].join(' · ')),
            trailing: (r['missing'] as List).isEmpty
                ? const StatusChip.success(S.khataOpened)
                : StatusChip.danger(S.khataMissing((r['missing'] as List).join(' + '))),
            onTap: () => controller.openCustomer(r['customer_id'] as int),
          ),
        'new-accounts' => ListTile(
            title: Text('${r['customer_name']} · ${r['label']}'),
            subtitle: Text([
              S.openedOn(Fmt.date(r['opening_date'])),
              if (r['created_by_name'] != null) S.openedBy('${r['created_by_name']}'),
            ].join(' · ')),
            trailing: Text('${Fmt.rupees(r['monthly_amount'].toString())}${S.perMonth}',
                style: const TextStyle(fontWeight: FontWeight.w700)),
            onTap: () => controller.openCustomer(r['customer_id'] as int),
          ),
        _ => ListTile(
            title: Row(children: [
              Flexible(child: Text('${r['user_name'] ?? '—'} · ${r['table_name']} #${r['row_id']}')),
              const SizedBox(width: 6),
              StatusChip(r['action'].toString()),
            ]),
            subtitle: Text([
              Fmt.timeOrDate(DateTime.parse(r['at'].toString())),
              if (r['reason'] != null) r['reason'],
              if (r['old_values'] != null) '${r['old_values']}',
              if (r['new_values'] != null) '→ ${r['new_values']}',
            ].join('\n'), maxLines: 5, overflow: TextOverflow.ellipsis),
          ),
      };
}
