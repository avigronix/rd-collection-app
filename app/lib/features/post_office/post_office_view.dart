import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/paginated_list.dart';
import '../../widgets/states.dart';
import 'post_office_controller.dart';

/// Post Office (design 07): ready hero, ginti tiles, tabs, Ready list (chuno), CSV + "Jama ho gaya".
class PostOfficeView extends GetView<PostOfficeController> {
  const PostOfficeView({super.key});

  static const _labels = {
    'ready': S.tabReady, 'short': S.tabKam, 'warnings': S.tabLate, 'closing': S.tabClosing, 'done': S.tabDone,
  };

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text(S.postOffice),
            Text(S.poSub(Fmt.monthLabel(DateTime(Fmt.todayIndia().year, Fmt.todayIndia().month - 1))),
                style: const TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w400)),
          ]),
          actions: [
            TextButton.icon(
              key: const ValueKey('po-split'),
              onPressed: () => Get.toNamed(Routes.poSplit),
              icon: const Icon(Icons.call_split),
              label: const Text(S.poSplitShort),
            ),
            IconButton(
              tooltip: S.poFilter,
              icon: Obx(() => Icon(controller.postOffice.value == null ? Icons.filter_alt_outlined : Icons.filter_alt)),
              onPressed: () async {
                final name = await askText(context, S.poFilter, initial: controller.postOffice.value ?? '', minLength: 0);
                if (name != null) controller.setPostOffice(name);
              },
            ),
          ],
        ),
        body: Obx(() {
          if (controller.loading.value) return const SkeletonList();
          if (controller.error.value.isNotEmpty && controller.items.isEmpty) {
            return ErrorState(message: controller.error.value, onRetry: controller.load);
          }
          final list = controller.items;
          return PaginatedList(
            header: _header(),
            itemCount: list.isEmpty ? 1 : list.length,
            hasMore: controller.hasMore.value,
            onLoadMore: () => controller.loadItems(more: true),
            onRefresh: controller.load,
            itemBuilder: (c, i) => list.isEmpty ? const EmptyState(text: S.nothingHere) : Card(child: _row(c, list[i])),
          );
        }),
        bottomNavigationBar: Obx(() => controller.tab.value != 'ready' || controller.items.isEmpty
            ? const SizedBox.shrink()
            : SafeArea(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Row(children: [
                      Expanded(
                        child: OutlinedButton.icon(
                          key: const ValueKey('po-csv'),
                          onPressed: controller.busy.value ? null : controller.shareCsv,
                          icon: const Icon(Icons.table_view_outlined),
                          label: const Text(S.agentPortal),
                        ),
                      ),
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        key: const ValueKey('po-pdf'),
                        style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
                        onPressed: controller.busy.value ? null : controller.sharePdf,
                        icon: const Icon(Icons.picture_as_pdf_outlined),
                        label: const Text(S.pdf),
                      ),
                    ]),
                    const SizedBox(height: 8),
                    FilledButton(
                      key: const ValueKey('po-deposit'),
                      onPressed: controller.busy.value ? null : () => _deposit(context),
                      child: const Text(S.jamaHoGaya),
                    ),
                  ]),
                ),
              )),
      );

  Widget _header() {
    final r = controller.ready.value ?? const {};
    final missing = (r['po_no_missing'] as int?) ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: AppDecor.hero(AppColors.postOffice),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Text(S.poReadyHero, style: TextStyle(color: Colors.white70)),
          FittedBox(
            child: Text(Fmt.rupees((r['total_amount'] ?? '0').toString()),
                style: const TextStyle(color: Colors.white, fontSize: 32, fontWeight: FontWeight.w800)),
          ),
          Text('${S.nAccount((r['total'] as int?) ?? 0)} · ${S.defaultFee(Fmt.rupees((r['total_fee'] ?? '0').toString()))}',
              style: const TextStyle(color: Colors.white70)),
          if (missing > 0) ...[
            const SizedBox(height: 6),
            Text(S.poNoMissingCount(missing), style: const TextStyle(color: Colors.white, fontSize: 13)),
          ],
        ]),
      ),
      const SizedBox(height: 10),
      Row(children: [
        _Tile(S.kamAaya, controller.totals['short'] ?? 0, AppColors.dangerText, () => controller.setTab('short')),
        _Tile(S.lateWarn, controller.totals['warnings'] ?? 0, AppColors.cashChipText, () => controller.setTab('warnings')),
        _Tile(S.closingLabel, controller.totals['closing'] ?? 0, AppColors.onlineChipText, () => controller.setTab('closing')),
      ]),
      const SizedBox(height: 10),
      SizedBox(
        height: 44,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final t in PostOfficeController.tabs)
            Padding(
              padding: const EdgeInsets.only(right: 8),
              child: ChoiceChip(
                label: Text(t == 'done' ? _labels[t]! : '${_labels[t]} ${controller.totals[t] ?? 0}'),
                selected: controller.tab.value == t,
                onSelected: (_) => controller.setTab(t),
              ),
            ),
        ]),
      ),
    ]);
  }

  Widget _row(BuildContext context, Map<String, dynamic> r) {
    final title = '${r['qr_code'] ?? ''} · ${r['customer_name'] ?? ''}';
    switch (controller.tab.value) {
      case 'ready':
        final id = r['rd_account_id'] as int;
        final fee = Fmt.toPaise(r['default_fee'].toString()) ?? 0;
        return CheckboxListTile(
          value: controller.selected.contains(id),
          onChanged: (_) => controller.toggle(id),
          controlAffinity: ListTileControlAffinity.leading,
          title: Text(title),
          subtitle: Text([
            r['po_account_no'] ?? '',
            if (r['aslaas_no'] != null) 'ASLAAS ${r['aslaas_no']}',
            S.months(r['months_count'] as int),
            if (fee > 0) S.defaultFee(Fmt.rupees(r['default_fee'].toString())),
          ].where((e) => e.toString().isNotEmpty).join(' · ')),
          secondary: Text(Fmt.rupees(r['amount'].toString()), style: const TextStyle(fontWeight: FontWeight.w800)),
        );
      case 'short':
        return ListTile(
          title: Text(title),
          subtitle: Text('${Fmt.monthLabel(DateTime.parse('${r['month']}-01'))} · '
              '${S.collectedShort(Fmt.rupees(r['collected'].toString()), Fmt.rupees(r['short'].toString()))}'),
        );
      case 'warnings':
        return ListTile(
          title: Text(title),
          subtitle: Text(r['message'].toString()),
          trailing: TextButton(
            onPressed: () => controller.makeMessage(r, 'default_fee'),
            child: const Text(S.makeFeeMsg),
          ),
        );
      case 'closing':
        return ListTile(
          title: Text(title),
          subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${r['reason']} · ${r['installments_done']}'),
            Wrap(spacing: 8, children: [
              TextButton(
                onPressed: () => controller.makeMessage(r, 'maturity'),
                child: const Text(S.makeMaturityMsg),
              ),
              TextButton.icon(
                key: ValueKey('paid-out-${r['rd_account_id']}'),
                icon: const Icon(Icons.check_circle_outline),
                label: const Text(S.paidOut),
                onPressed: () async {
                  if (await confirmDialog(context, S.paidOutConfirm('${r['customer_name'] ?? ''}'))) {
                    await controller.closeAccount(r);
                  }
                },
              ),
            ]),
          ]),
        );
      default: // done
        return ListTile(
          title: Text('${Fmt.monthLabel(DateTime.parse('${r['month']}-01'))} · ${S.nAccount(r['items_count'] as int)}'),
          subtitle: Text(S.refShort((r['reference_no'] ?? '').toString(), Fmt.date(r['deposited_on']))),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            Text(Fmt.rupees(r['total_amount'].toString()), style: const TextStyle(fontWeight: FontWeight.w800)),
            IconButton(
              tooltip: S.undoDeposit,
              icon: const Icon(Icons.undo),
              onPressed: () async {
                final reason = await askText(context, S.undoReason, minLength: 3);
                if (reason != null) await controller.undo(r, reason);
              },
            ),
          ]),
        );
    }
  }

  Future<void> _deposit(BuildContext context) async {
    final n = controller.chosen.length;
    if (n == 0) return toast(S.noneSelected);
    final ok = await confirmDialog(context, S.jamaConfirm(n, Fmt.rupees(Fmt.paiseToText(controller.chosenPaise))));
    if (!ok || !context.mounted) return;
    final ref = await askText(context, S.refNo, minLength: 2);
    if (ref != null) await controller.deposit(ref);
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.n, this.color, this.onTap);

  final String label;
  final int n;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Card(
          child: InkWell(
            borderRadius: BorderRadius.circular(18),
            onTap: onTap,
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600, fontSize: 13)),
                Text('$n', style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
              ]),
            ),
          ),
        ),
      );
}
