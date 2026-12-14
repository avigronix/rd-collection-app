import 'package:get/get.dart';

import '../../core/brand.dart';
import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/customer_picker.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/avatar.dart';
import '../../widgets/home_placeholder.dart';
import '../../widgets/icon_bubble.dart';
import '../../widgets/section_title.dart';
import '../../widgets/states.dart';
import '../../widgets/sync_badge.dart';
import 'dashboard_controller.dart';

/// Admin Home (design 01): hero (aaj / mahina, cash / online), jaldi wale button, aaj ka kaam, online/statement
/// (juda, pehchaan baaki, statement baaki, naye khate), collector aaj laya / mila / farak + "Cash mil gaya".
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
              _online(d),
              const SizedBox(height: 14),
              _cash(context),
            ]),
          );
        }),
      );

  Widget _actions(BuildContext context) => Row(children: [
        _Action(S.nayiEntry, Icons.add_rounded, Brand.primary, primary: true, onTap: () async {
          final c = await pickCustomer(context, controller.searchCustomers);
          if (c != null) await controller.newEntry(c);
        }),
        _Action(S.onlineAaya, Icons.qr_code_2, AppColors.indigo,
            badge: controller.count('bank_unknown'), onTap: () => controller.tab(2)),
        _Action(S.message, Icons.chat_bubble_outline, AppColors.emerald,
            badge: controller.count('messages_pending'), onTap: () => controller.tab(3)),
        _Action(S.postOffice, Icons.local_post_office_outlined, AppColors.postOffice,
            onTap: () => controller.open(Routes.postOffice)),
      ]);

  Widget _kaam() {
    final rows = [
      (S.onlineMilanBaaki, controller.count('bank_unknown'), AppColors.indigo, Icons.qr_code_2, () => controller.tab(2), S.nPayment),
      (S.messageBhejneHain, controller.count('messages_pending'), AppColors.emerald, Icons.chat_bubble_outline,
          () => controller.tab(3), null),
      (S.lateAccounts, controller.count('defaulted_accounts'), AppColors.rose, Icons.warning_amber_rounded,
          () => controller.open(Routes.report('baaki')), S.nAccount),
      (S.handoverBaaki, controller.count('handovers_pending'), AppColors.orange, Icons.handshake_outlined,
          () => controller.open(Routes.handovers), null),
      (S.shikayatBaaki, controller.count('complaints_open'), AppColors.rose, Icons.support_agent,
          () => controller.open(Routes.complaints), null),
      (S.alertsLabel, controller.count('alerts_7_days'), AppColors.rose, Icons.notifications_active_outlined,
          () => controller.open(Routes.alerts), null),
      (S.syncBaakiPhones, controller.count('sync_pending'), AppColors.amber, Icons.sync_problem_outlined,
          () => controller.open(Routes.users), null),
      (S.poReadyLabel, controller.count('po_ready'), AppColors.postOffice, Icons.local_post_office_outlined,
          () => controller.open(Routes.postOffice), S.nAccount),
    ].where((r) => r.$2 > 0).toList();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle(S.aajKaKaam),
      Card(
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4),
          child: Column(children: [
            if (rows.isEmpty)
              const ListTile(
                leading: IconBubble(Icons.check_rounded, AppColors.emerald, size: 40),
                title: Text(S.sabKaamHoGaya),
              ),
            for (final (i, (label, n, color, icon, onTap, fmt)) in rows.indexed) ...[
              if (i > 0) const Divider(indent: 68),
              ListTile(
                onTap: onTap,
                leading: IconBubble(icon, color, size: 40),
                title: Text(label, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w600)),
                trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                  StatusChip(fmt == null ? '$n' : fmt(n), bg: color.withValues(alpha: 0.12), fg: color),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right, color: AppColors.muted, size: 20),
                ]),
              ),
            ],
          ]),
        ),
      ),
    ]);
  }

  /// Online: aaj statement se juda, pehchaan baaki, statement baaki (collector "Online diya") + is mahine naye khate.
  Widget _online(Map<String, dynamic> d) {
    Widget tile(String key, String label, String amount, String? sub, Color color, VoidCallback onTap) => Expanded(
          child: Card(
            key: ValueKey(key),
            child: InkWell(
              borderRadius: BorderRadius.circular(18),
              onTap: onTap,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(label, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                  const SizedBox(height: 4),
                  FittedBox(
                    child: Text(amount, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800, color: color)),
                  ),
                  if (sub != null) Text(sub, style: const TextStyle(color: AppColors.muted, fontSize: 12)),
                ]),
              ),
            ),
          ),
        );
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const SectionTitle(S.onlineAaj),
      Row(children: [
        tile('dash-matched', S.statementJudaToday, Fmt.rupees('${d['statement_matched_today'] ?? 0}'), null,
            AppColors.successText, () => controller.tab(2)),
        const SizedBox(width: 8),
        tile('dash-unknown', S.pehchaanBaakiAmt, Fmt.rupees('${d['bank_unknown_amount'] ?? 0}'),
            S.nPayment(controller.count('bank_unknown')), AppColors.indigo, () => controller.tab(2)),
      ]),
      Row(children: [
        tile('dash-claims', S.statementBaakiLabel, Fmt.rupees('${d['claims_pending'] ?? 0}'),
            S.nClaims(controller.count('claims_pending_count')), AppColors.online, () => controller.tab(2)),
        const SizedBox(width: 8),
        tile('dash-new-accounts', S.newAccountsMonth, '${controller.count('new_accounts_month')}', null,
            AppColors.emerald, () => controller.open(Routes.report('new-accounts'))),
      ]),
    ]);
  }

  /// Har collector aaj: laya / mila / farak (laal), haath me; tap => "Cash mil gaya" (asal me kitna mila).
  Widget _cash(BuildContext context) {
    final rows = controller.collectors;
    if (rows.isEmpty) return const SizedBox.shrink();
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      SectionTitle(S.collectorsToday,
          padding: const EdgeInsets.fromLTRB(2, 0, 0, 0),
          action: TextButton(onPressed: () => controller.open(Routes.handovers), child: const Text(S.sabDekho))),
      Card(
        child: Column(children: [
          for (final (i, c) in rows.indexed) ...[
            if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
            ListTile(
              key: ValueKey('collector-${c['collector_id']}'),
              leading: Avatar(initials: '${c['collector_name']}'.isEmpty ? '?' : '${c['collector_name']}'[0], size: 36),
              title: Text('${c['collector_name']}', style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(S.layaMila(Fmt.rupees('${c['laya']}'), Fmt.rupees('${c['mila']}'))),
                Text(S.haathMe(Fmt.rupees('${c['cash_in_hand']}'))),
                if ((Fmt.toPaise('${c['farak']}') ?? 0) != 0)
                  Text(S.farakAmt(Fmt.rupees('${c['farak']}')),
                      style: const TextStyle(color: AppColors.dangerText, fontWeight: FontWeight.w700)),
              ]),
              trailing: TextButton(
                key: ValueKey('cash-mila-${c['collector_id']}'),
                onPressed: () => _cashMila(context, c),
                child: const Text(S.cashMila),
              ),
            ),
          ],
        ]),
      ),
    ]);
  }

  Future<void> _cashMila(BuildContext context, Map<String, dynamic> c) async {
    final amt = await askText(context, S.cashMilaTitle('${c['collector_name']}'),
        money: true, help: S.cashMilaHelp, initial: '${c['cash_in_hand']}'.replaceAll('.00', ''));
    if (amt == null || (Fmt.toPaise(amt) ?? -1) < 0) return;
    await controller.cashReceived(c, Fmt.paiseToText(Fmt.toPaise(amt)!));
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
      decoration: AppDecor.hero(),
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
            decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.16), borderRadius: BorderRadius.circular(14)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.end, children: [
              const Text(S.isMahine, style: TextStyle(color: Colors.white70, fontSize: 12)),
              Text(Fmt.rupees(month['total'].toString()),
                  style: const TextStyle(color: Colors.white, fontSize: 16, fontWeight: FontWeight.w700)),
            ]),
          ),
        ]),
        const SizedBox(height: 14),
        Row(children: [
          Expanded(child: _Tile(S.cash, today['cash'].toString(), month['cash'].toString(), const Color(0xFFFCD34D))),
          const SizedBox(width: 10),
          Expanded(child: _Tile(S.online, today['online'].toString(), month['online'].toString(), const Color(0xFFC7D2FE))),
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
        decoration: BoxDecoration(
          color: Colors.white.withValues(alpha: 0.14),
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Row(children: [
            Icon(Icons.circle, size: 9, color: dot),
            const SizedBox(width: 6),
            Text(label, style: TextStyle(color: dot, fontWeight: FontWeight.w700)),
          ]),
          FittedBox(
            child: Text(Fmt.rupees(today), style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
          ),
          Text(S.mahina(Fmt.rupees(month)), style: const TextStyle(color: Colors.white70, fontSize: 12)),
        ]),
      );
}

class _Action extends StatelessWidget {
  const _Action(this.label, this.icon, this.color, {required this.onTap, this.primary = false, this.badge = 0});

  final String label;
  final IconData icon;
  final Color color;
  final VoidCallback onTap;
  final bool primary;
  final int badge;

  @override
  Widget build(BuildContext context) => Expanded(
        child: InkWell(
          borderRadius: BorderRadius.circular(18),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 4),
            child: Column(children: [
              Badge(
                isLabelVisible: badge > 0,
                label: Text('$badge'),
                child: IconBubble(icon, color, size: 58, filled: primary),
              ),
              const SizedBox(height: 8),
              Text(label, textAlign: TextAlign.center, style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600)),
            ]),
          ),
        ),
      );
}
