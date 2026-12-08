import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../models/payment.dart';
import '../../widgets/entry_row.dart';
import '../../widgets/pager_list.dart';
import '../../widgets/states.dart';
import 'alerts_controller.dart';

/// Alerts: har entry + kyun (laal chips). Tap => account.
class AlertsView extends GetView<AlertsController> {
  const AlertsView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.alerts)),
        body: PagerList(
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
                EntryRow(p, onTap: () => controller.openAccount(p.rdAccountId)),
              ]),
            );
          },
        ),
      );
}
