import 'package:get/get.dart';

import '../core/formatters.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../services/api_client.dart';
import '../services/sync_service.dart';
import 'states.dart';

/// Upar hamesha: "3 entry sync baaki" (peela) / "Sab sync · 10:42" (hara) / galti ho to laal. Tap => sync sheet.
class SyncBadge extends StatelessWidget {
  const SyncBadge({super.key});

  @override
  Widget build(BuildContext context) {
    final sync = Get.find<SyncService>();
    return Obx(() {
      final n = sync.pending.value;
      final last = sync.lastSync.value;
      final (bg, fg) = sync.failed.value > 0
          ? (AppColors.dangerChip, AppColors.dangerText)
          : n > 0
              ? (AppColors.cashChip, AppColors.cashChipText)
              : (AppColors.successChip, AppColors.successText);
      final text = n > 0
          ? S.syncPending(n)
          : (last == null ? S.syncNow : S.allSynced(Fmt.timeOrDate(last)));
      return Padding(
        padding: const EdgeInsets.only(right: 8),
        child: Material(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          child: InkWell(
            key: const ValueKey('sync-badge'),
            borderRadius: BorderRadius.circular(20),
            onTap: () => Get.bottomSheet(const SyncSheet(), backgroundColor: AppColors.card, isScrollControlled: true),
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 36),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  sync.busy.value
                      ? SizedBox(width: 14, height: 14, child: CircularProgressIndicator(strokeWidth: 2, color: fg))
                      : Icon(n > 0 ? Icons.cloud_upload_outlined : Icons.cloud_done_outlined, size: 16, color: fg),
                  const SizedBox(width: 6),
                  Text(text, style: TextStyle(color: fg, fontSize: 12.5, fontWeight: FontWeight.w600)),
                ]),
              ),
            ),
          ),
        ),
      );
    });
  }
}

/// Neeche se khulti sheet: kitni baaki, aakhri sync, galti wali entries, "Abhi sync karo".
class SyncSheet extends StatefulWidget {
  const SyncSheet({super.key});

  @override
  State<SyncSheet> createState() => _SyncSheetState();
}

class _SyncSheetState extends State<SyncSheet> {
  final sync = Get.find<SyncService>();
  List<Map<String, dynamic>> failedItems = [];

  @override
  void initState() {
    super.initState();
    _loadFailed();
  }

  Future<void> _loadFailed() async {
    final rows = await sync.failedItems();
    if (mounted) setState(() => failedItems = rows);
  }

  Future<void> _syncNow() async {
    try {
      await sync.syncNow();
    } on AppError catch (e) {
      toast(e.message);
    }
    await _loadFailed();
  }

  @override
  Widget build(BuildContext context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(20, 16, 20, 16),
          child: Obx(() {
            final n = sync.pending.value;
            final last = sync.lastSync.value;
            final error = sync.lastError.value;
            return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(S.syncTitle, style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              Wrap(spacing: 8, runSpacing: 8, children: [
                n > 0 ? StatusChip.warn(S.syncPending(n)) : const StatusChip.success(S.allSyncedNow),
                if (sync.failed.value > 0) StatusChip.danger(S.syncFailedCount(sync.failed.value)),
              ]),
              const SizedBox(height: 8),
              Text(last == null ? S.neverSynced : S.lastSync(Fmt.timeOrDate(last)),
                  style: const TextStyle(color: AppColors.muted)),
              if (error != null) ...[
                const SizedBox(height: 4),
                Text(error, style: const TextStyle(color: AppColors.dangerText)),
              ],
              const SizedBox(height: 4),
              const Text(S.syncInfo, style: TextStyle(color: AppColors.muted, fontSize: 13)),
              if (failedItems.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text(S.syncFailedTitle, style: Theme.of(context).textTheme.titleSmall),
                const Text(S.syncFailedHelp, style: TextStyle(color: AppColors.muted, fontSize: 13)),
                const SizedBox(height: 6),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 220),
                  child: ListView(shrinkWrap: true, children: [for (final r in failedItems) _FailedRow(r)]),
                ),
              ],
              const SizedBox(height: 16),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  key: const ValueKey('sync-now'),
                  style: FilledButton.styleFrom(minimumSize: const Size(0, 52)),
                  onPressed: sync.busy.value ? null : _syncNow,
                  icon: sync.busy.value
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.sync),
                  label: Text(sync.busy.value ? S.syncing : S.syncNow),
                ),
              ),
            ]);
          }),
        ),
      );
}

/// Ek galti wali entry: raseed no. / ₹ / galti.
class _FailedRow extends StatelessWidget {
  const _FailedRow(this.row);

  final Map<String, dynamic> row;

  @override
  Widget build(BuildContext context) {
    final item = Map<String, dynamic>.from(row['item'] as Map);
    final title = [
      item['receipt_no'] ?? row['type'],
      if (item['amount'] != null) Fmt.rupees(item['amount'].toString()),
    ].join(' · ');
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(title, style: const TextStyle(fontWeight: FontWeight.w600)),
        Text(row['last_error'].toString(), style: const TextStyle(color: AppColors.dangerText, fontSize: 13)),
      ]),
    );
  }
}
