import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/payment.dart';
import '../../widgets/entry_row.dart';
import '../../widgets/pager_list.dart';
import '../../widgets/states.dart';
import 'alerts_controller.dart';

/// Alerts: do tab — flag wali entries (laal chips, tap => customer) / online dave jo statement me nahi mile.
class AlertsView extends GetView<AlertsController> {
  const AlertsView({super.key});

  @override
  Widget build(BuildContext context) => DefaultTabController(
        length: 2,
        child: Scaffold(
          appBar: AppBar(
            title: const Text(S.alerts),
            bottom: const TabBar(tabs: [Tab(text: S.alertEntries), Tab(text: S.alertClaims)]),
          ),
          body: TabBarView(children: [_entries(), _claims()]),
        ),
      );

  Widget _entries() => PagerList(
        pager: controller.list,
        empty: S.noAlerts,
        itemBuilder: (c, r) {
          final p = Payment(Map<String, dynamic>.from(r['payment'] as Map));
          return Card(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 0),
                child: Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final l in (r['labels'] as List)) StatusChip.danger(l.toString()),
                ]),
              ),
              EntryRow(p, onTap: () => controller.openCustomer(p.customerId)),
            ]),
          );
        },
      );

  /// "Ramesh Kumar · 04-12-2026 · Kapil" + laal: "₹500 bataya · ₹300 mila · ₹200 nahi mila".
  Widget _claims() => PagerList(
        pager: controller.claims,
        empty: S.noClaimAlerts,
        itemBuilder: (c, r) {
          final said = Fmt.toPaise('${r['amount'] ?? 0}') ?? 0, got = Fmt.toPaise('${r['mila'] ?? 0}') ?? 0;
          String rs(int p) => Fmt.rupees(Fmt.paiseToText(p));
          return Card(
            child: ListTile(
              key: ValueKey('claim-${r['id']}'),
              onTap: () => controller.openCustomer(r['customer_id'] as int?),
              title: Text('${r['customer_name'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text([Fmt.date(r['visit_on']), if (r['collector_name'] != null) '${r['collector_name']}'].join(' · '),
                    style: const TextStyle(color: AppColors.muted)),
                const SizedBox(height: 6),
                StatusChip.danger(S.claimGap(rs(said), rs(got), rs(said - got))),
              ]),
              trailing: const Icon(Icons.chevron_right),
            ),
          );
        },
      );
}
