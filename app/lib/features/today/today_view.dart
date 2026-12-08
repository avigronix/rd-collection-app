import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/rd_account.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/avatar.dart';
import '../../widgets/paginated_list.dart';
import '../../widgets/search_field.dart';
import '../../widgets/states.dart';
import '../../widgets/sync_badge.dart';
import 'today_controller.dart';

/// Vasuli wale ka "Aaj": baaki wale upar, har ghar par tap => Cash entry / Online diya / Nahi diya.
class TodayView extends GetView<TodayController> {
  const TodayView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.todayTitle), actions: const [SyncBadge()]),
        body: Column(children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
            child: SearchField(
              controller: controller.search,
              hint: S.searchCustomer,
              onChanged: (v) => controller.query.value = v,
            ),
          ),
          Obx(() => _Progress(done: controller.doneCount.value, total: controller.total.value)),
          Expanded(child: Obx(_list)),
        ]),
      );

  Widget _list() {
    final rows = controller.rows;
    if (!controller.loaded.value) return const SkeletonList();
    if (rows.isEmpty) {
      return RefreshIndicator.adaptive(
        onRefresh: controller.refreshFromServer,
        child: ListView(children: [
          EmptyState(text: controller.query.value.isEmpty ? S.noToday : S.noSearchResult, icon: Icons.today_outlined),
        ]),
      );
    }
    return PaginatedList(
      itemCount: rows.length,
      hasMore: controller.hasMore.value,
      onLoadMore: () => controller.load(more: true),
      onRefresh: controller.refreshFromServer,
      itemBuilder: (c, i) => _TodayTile(row: rows[i], onTap: () => _visitSheet(c, rows[i])),
    );
  }

  /// Is ghar ka nateeja chuno.
  Future<void> _visitSheet(BuildContext context, TodayRow row) async {
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (c) => SafeArea(
        child: SingleChildScrollView(
          padding:
const EdgeInsets.fromLTRB(20, 0, 20, 16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(row.customer.name, style: Theme.of(c).textTheme.titleLarge),
            const Text(S.visitTitle, style: TextStyle(color: AppColors.muted)),
            const SizedBox(height: 16),
            FilledButton.icon(
              key: const ValueKey('visit-cash'),
              style: FilledButton.styleFrom(minimumSize: const Size(0, 56)),
              onPressed: () => Navigator.pop(c, 'cash'),
              icon: const Icon(Icons.payments_outlined),
              label: const Text(S.visitCash),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('visit-online'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
              onPressed: () => Navigator.pop(c, 'online'),
              icon: const Icon(Icons.qr_code_2, color: AppColors.online),
              label: const Text(S.visitOnline),
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              key: const ValueKey('visit-nahi'),
              style: OutlinedButton.styleFrom(minimumSize: const Size(0, 52)),
              onPressed: () => Navigator.pop(c, 'nahi'),
              icon: const Icon(Icons.block, color: AppColors.dangerText),
              label: const Text(S.visitNahi),
            ),
            TextButton(onPressed: () => Navigator.pop(c, 'khata'), child: const Text(S.openKhata)),
          ]),
        ),
      ),
    );
    if (choice == null || !context.mounted) return;
    switch (choice) {
      case 'cash':
        final a = await _pickAccount(context, row.accounts);
        if (a != null) await controller.openEntry(a);
      case 'online':
        final a = await _pickAccount(context, row.accounts);
        if (a == null || !context.mounted) return;
        final amt = await askText(context, S.visitOnline,
            money: true, hint: S.onlineAmount, help: S.visitOnlineHelp, initial: '');
        if (amt == null || (Fmt.toPaise(amt) ?? 0) <= 0) return;
        await controller.saveVisit(row.customer, 'online', accountId: a.id, amount: Fmt.paiseToText(Fmt.toPaise(amt)!));
        toast(S.visitSaved);
      case 'nahi':
        final note = await askText(context, S.visitNahi, hint: S.visitNahiHint, minLength: 0);
        if (note == null) return;
        await controller.saveVisit(row.customer, 'nahi_diya', note: note);
        toast(S.visitSaved);
      case 'khata':
        await controller.openKhata(row.customer);
    }
  }

  /// Ek hi account => wahi. Kai => chuno.
  Future<RdAccount?> _pickAccount(BuildContext context, List<RdAccount> list) async {
    if (list.length == 1) return list.first;
    return showModalBottomSheet<RdAccount>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(S.pickAccount, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          for (final a in list)
            ListTile(
              title: Text('${a.qrCode} · ${S.roz(Fmt.rupees(a.daily))}'),
              trailing: a.baakiPaise > 0
                  ? Text(S.baaki(Fmt.rupees(a.baaki)), style: const TextStyle(color: AppColors.dangerText))
                  : const StatusChip.success(S.paid),
              onTap: () => Navigator.pop(c, a),
            ),
        ]),
      ),
    );
  }
}

class _Progress extends StatelessWidget {
  const _Progress({required this.done, required this.total});

  final int done;
  final int total;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.todayProgress(done, total), style: const TextStyle(color: AppColors.muted, fontSize: 13)),
          const SizedBox(height: 6),
          ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: total == 0 ? 0 : done / total,
              minHeight: 6,
              backgroundColor: AppColors.progressTrack,
            ),
          ),
        ]),
      );
}

class _TodayTile extends StatelessWidget {
  const _TodayTile({required this.row, required this.onTap});

  final TodayRow row;
  final VoidCallback onTap;

  Widget _chip() {
    final v = row.visit;
    if (row.cashPaise > 0) return StatusChip.success(S.cashDone(Fmt.rupees(Fmt.paiseToText(row.cashPaise))));
    if (v != null && v['result'] == 'online') return StatusChip.online(S.onlineSaid(Fmt.rupees(v['amount'].toString())));
    if (v != null) return const StatusChip.danger(S.nahiDiya);
    if (row.baakiPaise > 0) return StatusChip.danger(S.baaki(Fmt.rupees(Fmt.paiseToText(row.baakiPaise))));
    return const StatusChip.success(S.paid);
  }

  @override
  Widget build(BuildContext context) {
    final c = row.customer;
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(children: [
            Avatar(initials: c.initials),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(c.name, style: Theme.of(context).textTheme.titleMedium, maxLines: 1, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 2),
                Text([if ((c.village ?? '').isNotEmpty) c.village, c.mobileText].join(' · '),
                    style: const TextStyle(color: AppColors.muted), maxLines: 1, overflow: TextOverflow.ellipsis),
              ]),
            ),
            const SizedBox(width: 8),
            Opacity(opacity: row.done ? 0.85 : 1, child: _chip()),
          ]),
        ),
      ),
    );
  }
}
