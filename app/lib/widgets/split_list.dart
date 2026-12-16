import '../core/brand.dart';
import '../core/formatters.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';

/// "Kis khate me kitna": har khata alag line — naam, din (+ ab kab tak bhara), ₹ daayein.
/// rows = [{label, days, amount, till?}] (EntryController.splitRows). Nayi entry ka preview + raseed dono yahi.
class SplitList extends StatelessWidget {
  const SplitList(this.rows, {super.key});

  final List<Map<String, String>> rows;

  @override
  Widget build(BuildContext context) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const Text(S.splitTitle, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
        for (final (i, r) in rows.indexed)
          Padding(
            key: ValueKey('split-$i'),
            padding: const EdgeInsets.only(top: 8),
            child: Row(children: [
              const Icon(Icons.check_circle, color: Brand.primary, size: 20),
              const SizedBox(width: 8),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(r['label'] ?? '', style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                  Text(
                    [r['days'] ?? '', if (r['till'] != null) S.paidTill(Fmt.shortDate(r['till']))].join(' · '),
                    style: const TextStyle(color: AppColors.muted, fontSize: 12),
                  ),
                ]),
              ),
              Text(Fmt.rupees(r['amount']),
                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: Brand.primaryDark)),
            ]),
          ),
      ]);
}
