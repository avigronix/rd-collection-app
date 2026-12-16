import '../core/formatters.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../models/payment.dart';
import 'states.dart';

/// Ek entry ki line: Cash/UPI, din, Edited / Sync baaki chip, kisne liya, raseed no., amount.
class EntryRow extends StatelessWidget {
  const EntryRow(this.p, {super.key, this.extra, this.onTap, this.accountId});

  final Payment p;
  final int? accountId; // khata page: bada amount = is khate ka hissa, neeche "Kul entry ₹X"
  final String? extra; // jaise customer ka naam (Hisaab list)
  final VoidCallback? onTap; // admin: edit / delete

  @override
  Widget build(BuildContext context) {
    final online = p.isOnline;
    // ek entry kai khaton me bant-ti hai: khata page par sirf is khate ka hissa bada, poori entry chhoti
    final share = accountId == null ? null : p.shareFor(accountId!);
    final split = share != null && share != Fmt.toPaise(p.amount);
    return ListTile(
      onTap: onTap,
      leading: Container(
        width: 44,
        height: 44,
        alignment: Alignment.center,
        decoration: BoxDecoration(
            color: online ? AppColors.onlineChip : AppColors.cashChip, borderRadius: BorderRadius.circular(12)),
        child: Text(online ? 'UPI' : '₹',
            style: TextStyle(
                fontWeight: FontWeight.w800, color: online ? AppColors.onlineChipText : AppColors.cashChipText)),
      ),
      title: Row(children: [
        Flexible(child: Text('${online ? S.online : S.cash} · ${Fmt.shortDate(p.receivedOn)}')),
        if (p.edited) ...[
          const SizedBox(width: 6),
          StatusChip(p.editedAt == null ? S.edited : S.editedAt(Fmt.dateTime(p.editedAt)),
              bg: AppColors.editedChip, fg: AppColors.editedText),
        ],
        if (!p.synced) ...[
          const SizedBox(width: 6),
          const StatusChip.warn(S.syncBaaki),
        ],
      ]),
      subtitle: Text([
        ?extra,
        if (p.collectorName != null && !online) p.collectorName!,
        if (p.paidByName != null) S.paidByShort(p.paidByName!),
        if (p.receiptNo != null) '#${p.receiptNo}',
        if (p.note != null && p.note!.isNotEmpty) p.note!,
      ].join(' · ')),
      trailing: !split
          ? Text(Fmt.rupees(p.amount), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))
          : Column(mainAxisAlignment: MainAxisAlignment.center, crossAxisAlignment: CrossAxisAlignment.end, children: [
              Text(Fmt.rupees(Fmt.paiseToText(share)),
                  key: const ValueKey('entry-share'),
                  style: TextStyle(
                      fontWeight: FontWeight.w800, fontSize: 16, color: share == 0 ? AppColors.muted : null)),
              Text(S.entryTotal(Fmt.rupees(p.amount)), style: const TextStyle(color: AppColors.muted, fontSize: 12)),
            ]),
    );
  }
}
