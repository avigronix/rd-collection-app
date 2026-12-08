import 'package:get/get.dart';

import '../../core/brand.dart';
import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/entry_row.dart';
import '../../widgets/home_placeholder.dart';
import '../../widgets/paginated_list.dart';
import '../../widgets/states.dart';
import '../../widgets/sync_badge.dart';
import 'hisaab_controller.dart';

/// Vasuli wale ka "Hisaab": aaj liya, haath me cash, "Admin ko cash diya", handover list, meri entries.
class HisaabView extends GetView<HisaabController> {
  const HisaabView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.tabHisaab), actions: const [SyncBadge(), LogoutButton()]),
        body: Obx(() {
          if (!controller.loaded.value) return const SkeletonList();
          final list = controller.entries;
          return PaginatedList(
            header: _header(context),
            itemCount: list.isEmpty ? 1 : list.length,
            hasMore: controller.entriesMore.value,
            onLoadMore: () => controller.loadEntries(more: true),
            onRefresh: controller.refreshAll,
            itemBuilder: (_, i) => list.isEmpty
                ? const EmptyState(text: S.noEntries, icon: Icons.receipt_long_outlined)
                : Card(child: EntryRow(list[i])),
          );
        }),
      );

  Widget _header(BuildContext context) {
    final cash = controller.cash.value;
    final pending = Fmt.toPaise(cash?['pending_handover']?.toString() ?? '0') ?? 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Container(
        padding: const EdgeInsets.all(18),
        decoration: BoxDecoration(color: Brand.primaryDark, borderRadius: BorderRadius.circular(20)),
        child: Row(children: [
          Expanded(child: _HeroNumber(S.aajLiya, Fmt.paiseToText(controller.todayCashPaise.value))),
          Expanded(child: _HeroNumber(S.haathMeCash, Fmt.paiseToText(controller.cashInHandPaise))),
        ]),
      ),
      const SizedBox(height: 6),
      if (controller.unsyncedCashPaise.value > 0)
        Text(S.plusUnsynced(Fmt.rupees(Fmt.paiseToText(controller.unsyncedCashPaise.value))),
            style: const TextStyle(color: AppColors.cashChipText, fontSize: 13)),
      if (controller.cashError.value.isNotEmpty)
        Text(controller.cashError.value, style: const TextStyle(color: AppColors.muted, fontSize: 13)),
      if (pending > 0) ...[
        const SizedBox(height: 6),
        Align(alignment: Alignment.centerLeft, child: StatusChip.warn(S.pendingAsk(Fmt.rupees(Fmt.paiseToText(pending))))),
      ],
      const SizedBox(height: 12),
      FilledButton.icon(
        key: const ValueKey('ask-handover'),
        style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
        onPressed: controller.sending.value ? null : () => _ask(context),
        icon: const Icon(Icons.handshake_outlined),
        label: const Text(S.handoverAsk),
      ),
      if (controller.handovers.isNotEmpty) ...[
        const SizedBox(height: 18),
        const _Section(S.myHandovers),
        for (final h in controller.handovers) Card(child: HandoverTile(h)),
        if (controller.handoversMore.value)
          TextButton(onPressed: () => controller.loadHandovers(more: true), child: const Text(S.loadMore)),
      ],
      const SizedBox(height: 18),
      const _Section(S.myEntries),
    ]);
  }

  Future<void> _ask(BuildContext context) async {
    final inHand = controller.cashInHandPaise;
    final amt = await askText(context, S.handoverAmount,
        money: true, initial: inHand > 0 ? Fmt.paiseToText(inHand) : '');
    final paise = Fmt.toPaise(amt ?? '');
    if (paise == null || paise <= 0 || !context.mounted) return;
    final note = await askText(context, S.handoverNote, minLength: 0);
    if (note == null) return;
    await controller.askHandover(Fmt.paiseToText(paise), note.isEmpty ? null : note);
  }
}

class _HeroNumber extends StatelessWidget {
  const _HeroNumber(this.label, this.amount);

  final String label;
  final String amount;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(label, style: const TextStyle(color: Colors.white70)),
        const SizedBox(height: 4),
        FittedBox(
          child: Text(Fmt.rupees(amount),
              style: const TextStyle(color: Colors.white, fontSize: 26, fontWeight: FontWeight.w800)),
        ),
      ]);
}

class _Section extends StatelessWidget {
  const _Section(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(text.toUpperCase(),
            style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700, letterSpacing: 0.5)),
      );
}

/// Ek handover: maanga / mila / farak (laal) / status. Admin screen bhi isi ko use karti hai.
class HandoverTile extends StatelessWidget {
  const HandoverTile(this.h, {super.key, this.showName = false, this.trailing});

  final Map<String, dynamic> h;
  final bool showName;
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final status = h['status'] as String? ?? 'pending';
    final farak = Fmt.toPaise(h['farak']?.toString() ?? '0') ?? 0;
    final chip = switch (status) {
      'confirmed' => const StatusChip.success(S.hStatusConfirmed),
      'rejected' => const StatusChip.danger(S.hStatusRejected),
      _ => const StatusChip.warn(S.hStatusPending),
    };
    return ListTile(
      title: Text([
        if (showName) h['collector_name'] ?? '',
        Fmt.rupees(h['amount'].toString()),
      ].where((e) => e.toString().isNotEmpty).join(' · ')),
      subtitle: Text([
        Fmt.shortDate(h['given_on'].toString()),
        if (h['received_amount'] != null && status == 'confirmed') S.received(Fmt.rupees(h['received_amount'].toString())),
        if (farak != 0) S.farak(Fmt.rupees(h['farak'].toString())),
        if ((h['note'] ?? '').toString().isNotEmpty) h['note'],
        if ((h['admin_note'] ?? '').toString().isNotEmpty) h['admin_note'],
      ].join(' · '), style: TextStyle(color: farak != 0 ? AppColors.dangerText : null)),
      trailing: trailing ?? chip,
    );
  }
}
