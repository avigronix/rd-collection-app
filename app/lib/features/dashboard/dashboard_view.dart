import 'package:get/get.dart';

import '../../core/brand.dart';
import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/account_picker.dart';
import '../../widgets/avatar.dart';
import '../../widgets/home_placeholder.dart';
import '../../widgets/states.dart';
import '../../widgets/sync_badge.dart';
import 'dashboard_controller.dart';

/// Admin Home (design 01): hero (aaj / mahina, cash / online), jaldi wale button, aaj ka kaam, vasuli walon ka cash.
class DashboardView extends GetView<DashboardController> {
  const DashboardView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          toolbarHeight: 64,
          title: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(Fmt.date(Fmt.todayIndia()), style: const TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w400)),
            const Text(Brand.appName),
          ]),
          actions: [
            const SyncBadge(),
            PopupMenuButton<String>(
              key: const ValueKey('dash-menu'),
              onSelected: controller.open,
              itemBuilder: (_) => const [
                PopupMenuItem(value: Routes.alerts, child: Text(S.alerts)),
                PopupMenuItem(value: Routes.complaints, child: Text(S.complaints)),
                PopupMenuItem(value: Routes.users, child: Text(S.users)),
                PopupMenuItem(value: Routes.settings, child: Text(S.settings)),
              ],
            ),
            const LogoutButton(),
          ],
        ),
        body: Obx(() {
          final d = controller.data.value;
          if (d == null) {
            return controller.error.value.isEmpty
                ? const SkeletonList(count: 4, height: 110)
                : ErrorState(message: controller.error.value, onRetry: controller.load);
          }
          return RefreshIndicator.adaptive(
            onRefresh: controller.refreshAll,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
              if (controller.savedAt.value != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Text(S.oldData(Fmt.timeOrDate(controller.savedAt.value!)),
                      style: const TextStyle(fontSize: 12, color: AppColors.cashChipText)),
                ),
              _Hero(d),
              const SizedBox(height: 14),
              _actions(context),
              const SizedBox(height: 14),
              _kaam(),
              const SizedBox(height: 14),
              _cash(),
            ]),
          );
        }),
      );

  Widget _actions(BuildContext context) => Row(children: [
        _Action(S.nayiEntry, Icons.add, primary: true, onTap: () async {
          final c = await pickAccount(context, controller.searchAccounts);
          if (c != null) await controller.newEntry(c);
        }),
        _Action(S.onlineAaya, Icons.qr_code_2, badge: controller.count('bank_unknown'), onTap: () => controller.tab(2)),
        _Action(S.message, Icons.chat_bubble_outline, badge: controller.count('messages_pending'), onTap: () => controller.tab(3)),
        _Action(S.postOffice, Icons.mail_outline, onTap: () => controller.open(Routes.postOffice)),
      ]);

  Widget _kaam() {
    final rows = [
      (S.onlineMilanBaaki, controller.count('bank_unknown'), AppColors.cash, () => controller.tab(2), S.nPayment),
      (S.messageBhejneHain, controller.count('messages_pending'), AppColors.successText, () => controller.tab(3), null),
      (S.lateAccounts, controller.count('defaulted_accounts'), AppColors.dangerText, () => controller.open(Routes.report('baaki')), S.nAccount),
      (S.handoverBaaki, controller.count('handovers_pending'), AppColors.cash, () => controller.open(Routes.handovers), null),
      (S.shikayatBaaki, controller.count('complaints_open'), AppColors.dangerText, () => controller.open(Routes.complaints), null),
      (S.alertsLabel, controller.count('alerts_7_days'), AppColors.dangerText, () => controller.open(Routes.alerts), null),
      (S.syncBaakiPhones, controller.count('sync_pending'), AppColors.cash, () => controller.open(Routes.users), null),
      (S.poReadyLabel, controller.count('po_ready'), Brand.primary, () => controller.open(Routes.postOffice), S.nAccount),
    ].where((r) => r.$2 > 0).toList();
    return Card(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 6),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(S.aajKaKaam.toUpperCase(), style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
          if (rows.isEmpty)
            const Padding(padding: EdgeInsets.symmetric(vertical: 12), child: Text(S.sabKaamHoGaya)),
          for (final (label, n, color, onTap, fmt) in rows)
            InkWell(
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 12),
                child: Row(children: [
                  Icon(Icons.circle, size: 10, color: color),
                  const SizedBox(width: 12),
                  Expanded(child: Text(label, style: const TextStyle(fontSize: 15))),
                  StatusChip(fmt == null ? '$n' : fmt(n), bg: color.withValues(alpha: 0.12), fg: color),
                ]),
              ),
            ),
        ]),
      ),
    );
  }

  Widget _cash() {
    if (controller.cash.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Expanded(
          child: Text(S.vasuliWaleCash.toUpperCase(), style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
        ),
        TextButton(onPressed: () => controller.open(Routes.handovers), child: const Text(S.sabDekho)),
      ]),
      SizedBox(
        height: 116,
        child: ListView(scrollDirection: Axis.horizontal, children: [
          for (final c in controller.cash)
            SizedBox(
              width: 170,
              child: Card(
                child: InkWell(
                  borderRadius: BorderRadius.circular(18),
                  onTap: () => controller.open(Routes.handovers),
                  child: Padding(
                    padding: const EdgeInsets.all(12),
                    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      Row(children: [
                        Avatar(initials: c['collector_name'].toString().isEmpty ? '?' : c['collector_name'].toString()[0], size: 32),
                        const SizedBox(width: 8),
                        Expanded(child: Text(c['collector_name'].toString(), overflow: TextOverflow.ellipsis)),
                      ]),
                      const Spacer(),
                      Text(Fmt.rupees(c['cash_in_hand'].toString()), style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w800)),
                      Text('${S.todayCashLabel} ${Fmt.rupees(c['today_cash'].toString())}',
                          style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                    ]),
                  ),
                ),
              ),
            ),
        ]),
      ),
    ]);
  }
}

class _Hero extends StatelessWidget {
  const _Hero(this.d);

  final Map<String, dynamic> d;

  @override
  Widget build(BuildContext context) {
    final today = Map<String, dynamic>.from(d['today'] as Map);
    final month = Map<String, dynamic>.from(d['month'] as Map);
    return Container(
      padding: const EdgeInsets.all(18),
      decoration: BoxDecoration(color: Brand.primaryDark, borderRadius: BorderRadius.circular(22)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const Text(S.aajKiVasooli, style: TextStyle(color: Colors.white70)),
              FittedBox(
                child: Text(Fmt.rupees(today['total'].toString()),
                    style: const TextStyle(color: Colors.white, fontSize: 36, fontWeight: FontWeight.w800)),
              ),
              Text(S.expectedToday(Fmt.rupees(d['today_expected'].toString())),
                  style: const TextStyle(color: Colors.white70, fontSize: 12)),
            ]),
          ),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Text(S.isMahine, style: TextStyle(color: Colors.white70, fontSize: 12)),
              Text(Fmt.rupees(month['total'].toString()),
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _Tile(S.cash, today['cash'].toString(), month['cash'].toString(), AppColors.cash)),
          const SizedBox(width: 10),
          Expanded(child: _Tile(S.online, today['online'].toString(), month['online'].toString(), AppColors.onlineChip)),
        ]),
      ]),
    );
  }
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.today, this.month, this.dot);

  final String label;
  final String today;
  final String month;
  final Color dot;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.08), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.circle, size: 9, color: dot),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: dot)),
          ]),
          FittedBox(
            child: Text(Fmt.rupees(today), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
          ),
          Text(S.mahina(Fmt.rupees(month)), style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
      );
}

class _Action extends StatelessWidget {
  const _Action(this.label, this.icon, {required this.onTap, this.primary = false, this.badge = 0});

  final String label;
  final IconData icon;
  final VoidCallback onTap;
  final bool primary;
  final int badge;

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Column(children: [
            Badge(
              isLabelVisible: badge > 0,
              label: Text('$badge'),
              child: Container(
                width: 60,
                height: 60,
                decoration: BoxDecoration(
                  color: primary ? Brand.primary : AppColors.card,
                  borderRadius: BorderRadius.circular(18),
                  border: primary ? null : Border.all(color: AppColors.border),
                ),
                child: Icon(icon, color: primary ? Colors.white : AppColors.online),
              ),
            ),
            const SizedBox(height: 6),
            Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13)),
          ]),
        ),
      );
}
