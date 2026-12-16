import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/split_list.dart';
import '../../widgets/states.dart';
import 'receipt_controller.dart';

/// Raseed (entry save hote hi): raseed no., amount, din, kisne liya, baaki, sync status.
class ReceiptView extends GetView<ReceiptController> {
  const ReceiptView({super.key});

  @override
  Widget build(BuildContext context) {
    final d = controller.data;
    final split = [for (final r in (d['split'] as List? ?? const [])) Map<String, String>.from(r as Map)];
    return Scaffold(
      appBar: AppBar(title: const Text(S.receiptTitle), automaticallyImplyLeading: false),
      body: !controller.hasData
          ? const EmptyState(text: S.notFound)
          : ListView(padding: const EdgeInsets.all(16), children: [
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Column(children: [
                    const Icon(Icons.check_circle, size: 56, color: AppColors.successText),
                    const SizedBox(height: 8),
                    Text(Fmt.rupees(d['amount']),
                        key: const ValueKey('receipt-amount'),
                        style: const TextStyle(fontSize: 36, fontWeight: FontWeight.w800)),
                    const SizedBox(height: 4),
                    Text('${d['name']} · ${d['code']}', style: const TextStyle(color: AppColors.muted)),
                    const SizedBox(height: 10),
                    controller.synced ? const StatusChip.success(S.savedOnServer) : const StatusChip.warn(S.syncBaaki),
                    const Divider(height: 28),
                    _row(S.receiptNo(''), '${d['receipt_no'] ?? ''}'),
                    _row(S.din, Fmt.date(d['date'])),
                    if ((d['paid_by'] as String? ?? '').isNotEmpty) _row(S.paidBy, d['paid_by'] as String),
                    _row(S.liya, '${d['mode'] == 'online' ? S.online : S.cash} · ${d['liya'] ?? ''}'),
                    if (split.isEmpty && (d['allocation_text'] as String? ?? '').isNotEmpty)
                      _row(S.hisaab, d['allocation_text'] as String),
                    _row(S.baakiAfter, Fmt.rupees(d['baaki'])),
                    if (split.isNotEmpty) ...[
                      const Divider(height: 24),
                      SplitList(split),
                    ],
                  ]),
                ),
              ),
              if (!controller.synced)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(S.savedOffline, textAlign: TextAlign.center, style: TextStyle(color: AppColors.cashChipText)),
                ),
              if (controller.link == null)
                const Padding(
                  padding: EdgeInsets.only(top: 10),
                  child: Text(S.messagePending, textAlign: TextAlign.center, style: TextStyle(color: AppColors.muted)),
                ),
            ]),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            if (controller.link != null) ...[
              OutlinedButton.icon(
                onPressed: controller.openMessage,
                icon: const Icon(Icons.chat_outlined),
                label: Text(S.reopen(d['channel'] as String? ?? 'whatsapp')),
              ),
              const SizedBox(height: 8),
            ],
            FilledButton(key: const ValueKey('receipt-done'), onPressed: controller.done, child: const Text(S.done)),
          ]),
        ),
      ),
    );
  }

  static Widget _row(String k, String v) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(width: 110, child: Text(k.trim(), style: const TextStyle(color: AppColors.muted))),
          Expanded(child: Text(v, textAlign: TextAlign.end, style: const TextStyle(fontWeight: FontWeight.w600))),
        ]),
      );
}
