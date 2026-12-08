import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/avatar.dart';
import '../../widgets/states.dart';
import '../hisaab/hisaab_view.dart';
import 'handover_controller.dart';

/// Admin: "Confirm karne hain" (asal me mila amount; farak laal) + har vasuli wale ka haath ka cash ("Cash liya").
class HandoverView extends GetView<HandoverController> {
  const HandoverView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.handoverTitle)),
        body: Obx(() {
          if (controller.loading.value) return const SkeletonList();
          if (controller.error.value.isNotEmpty && controller.cash.isEmpty) {
            return ErrorState(message: controller.error.value, onRetry: controller.load);
          }
          return RefreshIndicator.adaptive(
            onRefresh: controller.load,
            child: ListView(padding: const EdgeInsets.all(16), children: [
              _title(S.pendingHandovers),
              if (controller.pending.isEmpty)
                const Padding(padding: EdgeInsets.all(12), child: Text(S.noPendingHandovers, style: TextStyle(color: AppColors.muted))),
              for (final h in controller.pending)
                Card(
                  child: Column(children: [
                    HandoverTile(h, showName: true, trailing: const SizedBox.shrink()),
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 12),
                      child: Row(children: [
                        Expanded(
                          child: OutlinedButton(
                            onPressed: controller.busy.value ? null : () => _reject(context, h),
                            child: const Text(S.reject),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: FilledButton(
                            key: ValueKey('confirm-${h['id']}'),
                            onPressed: controller.busy.value ? null : () => _confirm(context, h),
                            child: const Text(S.confirm),
                          ),
                        ),
                      ]),
                    ),
                  ]),
                ),
              if (controller.pendingMore.value)
                TextButton(onPressed: () => controller.loadPending(more: true), child: const Text(S.loadMore)),
              const SizedBox(height: 16),
              _title(S.allCollectors),
              for (final c in controller.cash) Card(child: _CashTile(c, onTake: () => _take(context, c))),
              if (controller.cashMore.value)
                TextButton(onPressed: () => controller.loadCash(more: true), child: const Text(S.loadMore)),
            ]),
          );
        }),
      );

  Widget _title(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Text(t.toUpperCase(), style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
      );

  Future<void> _confirm(BuildContext context, Map<String, dynamic> h) async {
    final amt = await askText(context, S.receivedAmount, money: true, initial: h['amount'].toString());
    final p = Fmt.toPaise(amt ?? '');
    if (p == null || p < 0) return;
    await controller.confirm(h['id'] as int, Fmt.paiseToText(p));
  }

  Future<void> _reject(BuildContext context, Map<String, dynamic> h) async {
    final note = await askText(context, S.rejectReason, minLength: 3);
    if (note != null) await controller.reject(h['id'] as int, note);
  }

  Future<void> _take(BuildContext context, Map<String, dynamic> c) async {
    final amt = await askText(context, S.takeCash, money: true, initial: c['cash_in_hand'].toString());
    final p = Fmt.toPaise(amt ?? '');
    if (p == null || p <= 0) return;
    await controller.takeCash(c['collector_id'] as int, Fmt.paiseToText(p));
  }
}

class _CashTile extends StatelessWidget {
  const _CashTile(this.c, {required this.onTake});

  final Map<String, dynamic> c;
  final VoidCallback onTake;

  @override
  Widget build(BuildContext context) {
    final name = c['collector_name'].toString();
    final pending = Fmt.toPaise(c['pending_handover'].toString()) ?? 0;
    return ListTile(
      leading: Avatar(initials: name.isEmpty ? '?' : name[0].toUpperCase()),
      title: Text(name),
      subtitle: Text([
        '${S.todayCashLabel} ${Fmt.rupees(c['today_cash'].toString())}',
        if (pending > 0) S.pendingAsk(Fmt.rupees(c['pending_handover'].toString())),
      ].join(' · ')),
      trailing: Row(mainAxisSize: MainAxisSize.min, children: [
        Text(Fmt.rupees(c['cash_in_hand'].toString()), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        IconButton(tooltip: S.takeCash, onPressed: onTake, icon: const Icon(Icons.call_received)),
      ]),
    );
  }
}
