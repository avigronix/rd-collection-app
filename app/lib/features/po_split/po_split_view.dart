import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/section_title.dart';
import '../../widgets/states.dart';
import 'po_split_controller.dart';

/// ₹20,000 split: khate chuno (default sab) => Split karo => har group ka PDF / Excel + ref no.
class PoSplitView extends GetView<PoSplitController> {
  const PoSplitView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.poSplit)),
        body: Obx(() {
          if (controller.loading.value) return const SkeletonList(count: 4, height: 72);
          if (controller.rows.isEmpty) {
            return controller.error.value.isNotEmpty
                ? ErrorState(message: controller.error.value, onRetry: controller.load)
                : const EmptyState(text: S.nothingHere, icon: Icons.local_post_office_outlined);
          }
          return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
            const Text(S.poSplitHelp, style: TextStyle(color: AppColors.muted, fontSize: 13)),
            const SizedBox(height: 8),
            if (controller.error.value.isNotEmpty)
              Container(
                key: const ValueKey('split-error'),
                padding: const EdgeInsets.all(12),
                margin: const EdgeInsets.only(bottom: 8),
                decoration: BoxDecoration(color: AppColors.dangerChip, borderRadius: BorderRadius.circular(12)),
                child: Text(controller.error.value,
                    style: const TextStyle(color: AppColors.dangerText, fontWeight: FontWeight.w600)),
              ),
            if (controller.result.value == null)
              Card(child: Column(children: [for (final r in controller.rows) _row(r)]))
            else
              for (final g in controller.groups) _group(context, g),
          ]);
        }),
        bottomNavigationBar: Obx(() => controller.loading.value || controller.rows.isEmpty
            ? const SizedBox.shrink()
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: controller.result.value == null
                      ? Column(mainAxisSize: MainAxisSize.min, children: [
                          Text(S.splitChosen(controller.ticked.length, Fmt.rupees(Fmt.paiseToText(controller.chosenTotal))),
                              style: const TextStyle(fontWeight: FontWeight.w700)),
                          const SizedBox(height: 6),
                          LoadingButton(
                            key: const ValueKey('split-do'),
                            label: S.splitDo,
                            loading: controller.busy.value,
                            onPressed: controller.ticked.isEmpty ? null : controller.split,
                          ),
                        ])
                      : OutlinedButton(onPressed: () => controller.result.value = null, child: const Text(S.back)),
                ),
              )),
      );

  /// Ek khata: tick + naam + PO no. + kis mahine se; overdue => mahine ka box (- / +).
  Widget _row(Map<String, dynamic> r) {
    final id = r['rd_account_id'] as int;
    final on = controller.ticked.contains(id);
    final n = controller.months[id] ?? 1;
    return CheckboxListTile(
      key: ValueKey('split-$id'),
      value: on,
      onChanged: (_) => controller.toggle(id),
      controlAffinity: ListTileControlAffinity.leading,
      title: Text('${r['customer_name']}', style: const TextStyle(fontWeight: FontWeight.w600)),
      subtitle: Text([
        '${r['po_account_no']}',
        Fmt.rupees('${r['monthly_amount']}'),
        S.splitFrom(Fmt.monthLabel(DateTime.parse('${r['from_month']}-01'))),
      ].join(' · ')),
      secondary: r['overdue'] == true
          ? Row(mainAxisSize: MainAxisSize.min, children: [
              IconButton(
                  key: ValueKey('split-minus-$id'),
                  onPressed: on ? () => controller.setMonths(id, n - 1) : null,
                  icon: const Icon(Icons.remove_circle_outline)),
              Text('$n', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              IconButton(
                  key: ValueKey('split-plus-$id'),
                  onPressed: on ? () => controller.setMonths(id, n + 1) : null,
                  icon: const Icon(Icons.add_circle_outline)),
            ])
          : null,
    );
  }

  Widget _group(BuildContext context, Map<String, dynamic> g) {
    final no = g['no'] as int;
    final ref = controller.savedRefs[no];
    final items = PoSplitController.itemsOf(g);
    return Card(
      key: ValueKey('group-$no'),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SectionTitle(S.splitGroupTitle(no), padding: EdgeInsets.zero),
          Text(S.splitGroupSummary(Fmt.rupees('${g['amount']}'), Fmt.rupees('${g['default_fee']}'), Fmt.rupees('${g['total']}')),
              style: const TextStyle(fontWeight: FontWeight.w700)),
          const Divider(),
          for (final i in items)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 2),
              child: Row(children: [
                Expanded(child: Text('${i['customer_name']} · ${i['po_account_no']}', style: const TextStyle(fontSize: 13))),
                Text('${i['months']} × · ${Fmt.rupees('${i['amount']}')}', style: const TextStyle(fontSize: 13)),
              ]),
            ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
            OutlinedButton.icon(
                onPressed: () => controller.sharePdf(g),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text(S.pdf)),
            OutlinedButton.icon(
                onPressed: () => controller.shareExcel(g), icon: const Icon(Icons.table_chart_outlined), label: const Text(S.excel)),
            if (ref != null)
              StatusChip.success(S.splitRefDone(ref))
            else
              FilledButton(
                key: ValueKey('group-ref-$no'),
                onPressed: () async {
                  final r = await askText(context, S.splitRef, minLength: 3);
                  if (r != null) await controller.saveRef(g, r.trim());
                },
                child: const Text(S.splitRef),
              ),
          ]),
        ]),
      ),
    );
  }
}
