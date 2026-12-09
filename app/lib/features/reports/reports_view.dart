import 'package:fl_chart/fl_chart.dart';
import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/avatar.dart';
import '../../widgets/states.dart';
import '../../widgets/section_title.dart';
import '../../widgets/icon_bubble.dart';
import 'reports_controller.dart';

/// Report (design 08): kul vasooli + chart (cash niche, online upar), vasuli wale, shortcuts.
class ReportsView extends GetView<ReportsController> {
  const ReportsView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: const Text(S.reportTitle), actions: [
          Obx(() => PopupMenuButton<int>(
                key: const ValueKey('range'),
                initialValue: controller.range.value,
                onSelected: controller.setRange,
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 7, child: Text(S.last7)),
                  PopupMenuItem(value: 30, child: Text(S.last30)),
                  PopupMenuItem(value: 0, child: Text(S.thisMonth)),
                ],
                child: Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 12),
                  child: Row(children: [
                    Text(switch (controller.range.value) { 7 => S.last7, 30 => S.last30, _ => S.thisMonth }),
                    const Icon(Icons.arrow_drop_down),
                  ]),
                ),
              )),
        ]),
        body: Obx(() {
          if (controller.loading.value) return const SkeletonList(count: 3, height: 160);
          if (controller.error.value.isNotEmpty && controller.days.isEmpty) {
            return ErrorState(message: controller.error.value, onRetry: controller.load);
          }
          return RefreshIndicator.adaptive(
            onRefresh: controller.load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
              _chartCard(),
              const SizedBox(height: 16),
              _title(S.collectorsTitle),
              for (final c in controller.collectors) Card(child: _collector(context, c)),
              if (controller.collectorsMore.value)
                TextButton(onPressed: () => controller.loadCollectors(more: true), child: const Text(S.loadMore)),
              const SizedBox(height: 12),
              GridView.count(
                crossAxisCount: 2,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                childAspectRatio: 2.4,
                mainAxisSpacing: 8,
                crossAxisSpacing: 8,
                children: [
                  _Shortcut(S.baakiWale, Icons.warning_amber_rounded, AppColors.rose, () => controller.openList('baaki')),
                  _Shortcut(S.monthlyReport, Icons.calendar_month_outlined, AppColors.sky, () => controller.openList('monthly')),
                  _Shortcut(S.growthReport, Icons.trending_up, AppColors.emerald, () => controller.openList('growth')),
                  _Shortcut(S.khataReport, Icons.menu_book_outlined, AppColors.amber, () => controller.openList('khata')),
                  _Shortcut(S.auditLog, Icons.history, AppColors.violet, () => controller.openList('audit')),
                  _Shortcut(S.handoverTitle, Icons.handshake_outlined, AppColors.orange, () => controller.open(Routes.handovers)),
                  _Shortcut(S.alerts, Icons.notifications_outlined, AppColors.indigo, () => controller.open(Routes.alerts)),
                ],
              ),
            ]),
          );
        }),
      );

  Widget _title(String t) => SectionTitle(t);

  Widget _chartCard() {
    final days = controller.days;
    final total = controller.cashPaise + controller.onlinePaise;
    double rupees(Object? v) => (Fmt.toPaise(v.toString()) ?? 0) / 100;
    final maxY = days.fold<double>(0, (m, d) => rupees(d['total']) > m ? rupees(d['total']) : m);
    final every = days.length > 10 ? (days.length / 6).ceil() : 1; // neeche har din ka naam na ho to bheed
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                const Text(S.kulVasooli, style: TextStyle(color: AppColors.muted)),
                FittedBox(
                  child: Text(Fmt.rupees(Fmt.paiseToText(total)), style: const TextStyle(fontSize: 30, fontWeight: FontWeight.w800)),
                ),
              ]),
            ),
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              _Legend(AppColors.cash, S.cashAmt(Fmt.rupees(Fmt.paiseToText(controller.cashPaise)))),
              _Legend(AppColors.online, S.onlineAmt(Fmt.rupees(Fmt.paiseToText(controller.onlinePaise)))),
            ]),
          ]),
          const SizedBox(height: 16),
          SizedBox(
            height: 200,
            child: BarChart(BarChartData(
              maxY: maxY == 0 ? 1 : maxY * 1.15,
              gridData: const FlGridData(show: false),
              borderData: FlBorderData(show: false),
              barTouchData: BarTouchData(enabled: false),
              titlesData: FlTitlesData(
                leftTitles: const AxisTitles(),
                rightTitles: const AxisTitles(),
                topTitles: const AxisTitles(),
                bottomTitles: AxisTitles(
                  sideTitles: SideTitles(
                    showTitles: true,
                    reservedSize: 24,
                    getTitlesWidget: (v, _) {
                      final i = v.toInt();
                      if (i < 0 || i >= days.length || i % every != 0) return const SizedBox.shrink();
                      return Text(Fmt.shortDate(days[i]['day']), style: const TextStyle(fontSize: 11, color: AppColors.muted));
                    },
                  ),
                ),
              ),
              barGroups: [
                for (var i = 0; i < days.length; i++)
                  BarChartGroupData(x: i, barRods: [
                    BarChartRodData(
                      toY: rupees(days[i]['total']),
                      width: days.length > 10 ? 6 : 22,
                      borderRadius: const BorderRadius.vertical(top: Radius.circular(6)),
                      rodStackItems: [
                        BarChartRodStackItem(0, rupees(days[i]['cash']), AppColors.cash),
                        BarChartRodStackItem(rupees(days[i]['cash']), rupees(days[i]['total']), AppColors.online),
                      ],
                    ),
                  ]),
              ],
            )),
          ),
        ]),
      ),
    );
  }

  Widget _collector(BuildContext context, Map<String, dynamic> c) {
    final name = c['collector_name'].toString();
    final extra = [
      if ((c['time_farak'] as int? ?? 0) > 0) S.timeFarak(c['time_farak'] as int),
      if ((c['far_entries'] as int? ?? 0) > 0) S.farEntries(c['far_entries'] as int),
    ];
    return ListTile(
      leading: Avatar(initials: name.isEmpty ? '?' : name[0].toUpperCase()),
      title: Text(name),
      subtitle: Text([
        S.collectorLine(Fmt.rupees(c['cash'].toString()), c['percent'] as int, c['visited'] as int, c['missed'] as int),
        ...extra,
      ].join('\n')),
      trailing: Text(S.inHand(Fmt.rupees(c['cash_in_hand'].toString())),
          style: const TextStyle(fontWeight: FontWeight.w700)),
      onTap: () => _day(context, c),
    );
  }

  /// Aaj ka din: kis ghar gaya, cash, baaki, ghar se door.
  Future<void> _day(BuildContext context, Map<String, dynamic> c) async {
    final rows = await controller.collectorDay(c['collector_id'] as int);
    if (!context.mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => SizedBox(
        height: MediaQuery.of(context).size.height * 0.7,
        child: Column(children: [
          Text('${c['collector_name']} · ${S.collectorDay}', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          Expanded(
            child: rows.isEmpty
                ? const EmptyState(text: S.nothingHere)
                : ListView.builder(
                    itemCount: rows.length,
                    itemBuilder: (_, i) {
                      final r = rows[i];
                      final result = r['result'].toString();
                      return ListTile(
                        title: Text(r['customer_name'].toString()),
                        subtitle: Text([
                          if (r['distance_m'] != null) S.distance(r['distance_m'] as int),
                          if ((Fmt.toPaise(r['baaki'].toString()) ?? 0) > 0) S.baaki(Fmt.rupees(r['baaki'].toString())),
                        ].join(' · ')),
                        trailing: switch (result) {
                          'cash' => StatusChip.success(S.cashDone(Fmt.rupees(r['cash'].toString()))),
                          'online' => const StatusChip.online(S.visitOnline),
                          'nahi_diya' => const StatusChip.warn(S.nahiDiya),
                          _ => const StatusChip.danger(S.chhoota),
                        },
                        tileColor: r['far'] == true ? AppColors.dangerChip : null,
                      );
                    },
                  ),
          ),
        ]),
      ),
    );
  }
}

class _Legend extends StatelessWidget {
  const _Legend(this.color, this.text);

  final Color color;
  final String text;

  @override
  Widget build(BuildContext context) => Row(children: [
        Container(width: 12, height: 12, decoration: BoxDecoration(color: color, borderRadius: BorderRadius.circular(3))),
        const SizedBox(width: 6),
        Text(text, style: const TextStyle(fontSize: 13)),
      ]);
}

class _Shortcut extends StatelessWidget {
  const _Shortcut(this.label, this.icon, this.color, this.onTap);

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Card(
        margin: EdgeInsets.zero,
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              IconBubble(icon, color, size: 38),
              const SizedBox(width: 10),
              Expanded(child: Text(label, style: const TextStyle(fontWeight: FontWeight.w600), maxLines: 2)),
            ]),
          ),
        ),
      );
}
