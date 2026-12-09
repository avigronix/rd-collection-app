import '../core/brand.dart';
import '../core/formatters.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../models/rd_account.dart';
import 'states.dart';

/// RD account ka card: code · mahina, roz/maturity, status, is mahine ka progress, baaki.
class AccountCard extends StatelessWidget {
  const AccountCard({super.key, required this.account, this.onTap, this.staff = true});

  final RdAccount account;
  final VoidCallback? onTap;
  final bool staff; // false = customer app (andar ke chip jaise "PO no. baaki" nahi)

  static Widget statusChip(RdAccount a) => switch (a.status) {
    'defaulted' => const StatusChip.danger(S.statusLate),
    'discontinued' => const StatusChip(S.statusDiscontinued),
    'matured' => const StatusChip(S.statusMatured),
    'closed' => const StatusChip(S.statusClosed),
    _ =>
      a.allPaid
          ? const StatusChip.success(S.allPaid)
          : (a.monthFull ? const StatusChip.success(S.poora) : const StatusChip.warn(S.adhoora)),
  };

  /// "Kul jama ₹3,000" — purane khate me saaf likho ki app se pehle ki kisht bhi judi hai.
  static String kulJamaText(RdAccount a) => a.oldInstallments > 0
      ? S.kulJamaWithOld(Fmt.rupees(a.totalJama), a.oldInstallments)
      : S.kulJama(Fmt.rupees(a.totalJama));

  @override
  Widget build(BuildContext context) {
    final a = account;
    final right = a.baakiPaise > 0
        ? Text(
            S.baaki(Fmt.rupees(a.baaki)),
            style: const TextStyle(color: AppColors.dangerText, fontWeight: FontWeight.w700),
          )
        : Text(
            a.advancePaise > 0 ? S.advance(Fmt.rupees(a.advance)) : S.monthPoora,
            style: const TextStyle(color: AppColors.successText, fontWeight: FontWeight.w700),
          );
    return Card(
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          '${a.qrCode} · ${Fmt.rupees(a.monthly)}${S.perMonth}',
                          style: Theme.of(context).textTheme.titleMedium,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          [
                            S.roz(Fmt.rupees(a.daily)),
                            if (a.maturityDate != null) S.maturity(Fmt.monthYear(a.maturityDate)),
                          ].join(' · '),
                          style: const TextStyle(color: AppColors.muted),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  statusChip(a),
                ],
              ),
              const SizedBox(height: 12),
              ClipRRect(
                borderRadius: BorderRadius.circular(6),
                child: LinearProgressIndicator(
                  value: a.monthProgress,
                  minHeight: 8,
                  backgroundColor: AppColors.progressTrack,
                  color: a.status == 'defaulted'
                      ? AppColors.rose
                      : (a.monthFull || a.allPaid ? AppColors.emerald : Brand.primary),
                ),
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Expanded(
                    child: Text(
                      a.noDueThisMonth ? S.monthPrepaid : S.jamaOf(Fmt.rupees(a.monthJama), Fmt.rupees(a.monthYog)),
                      style: const TextStyle(color: AppColors.muted),
                    ),
                  ),
                  right,
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  if (a.installmentsDone.isNotEmpty) StatusChip(S.kisht(a.installmentsDone)),
                  StatusChip(kulJamaText(a)),
                  if (staff && a.poNoMissing) const StatusChip.warn(S.poNoMissing),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
