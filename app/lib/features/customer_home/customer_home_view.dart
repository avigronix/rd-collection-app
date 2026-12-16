import 'package:get/get.dart';

import '../../core/brand.dart';
import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/account_card.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/home_placeholder.dart';
import '../../widgets/states.dart';
import '../../widgets/section_title.dart';
import '../../widgets/support_button.dart';
import 'customer_home_controller.dart';

/// Customer ka ghar: mere RD account (tap => calendar + entries + QR), meri shikayat, "Shikayat karein".
class CustomerHomeView extends GetView<CustomerHomeController> {
  const CustomerHomeView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: const Text(Brand.appName),
          actions: [
            IconButton(
              key: const ValueKey('change-pin'),
              tooltip: S.changePin,
              icon: const Icon(Icons.pin_outlined),
              onPressed: () => _changePin(context),
            ),
            const LogoutButton(),
          ],
        ),
        body: Obx(() {
          if (controller.loading.value) return const SkeletonList(count: 3, height: 120);
          if (controller.error.value.isNotEmpty) return ErrorState(message: controller.error.value, onRetry: controller.load);
          return RefreshIndicator.adaptive(
            onRefresh: controller.load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
              _hero(),
              const SizedBox(height: 16),
              const _Title(S.myAccounts),
              if (controller.accounts.isEmpty) const EmptyState(text: S.noAccounts, icon: Icons.savings_outlined),
              for (final a in controller.accounts)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: AccountCard(account: a, staff: false, onTap: () => controller.open(a)),
                ),
              if (controller.complaints.isNotEmpty) ...[
                const SizedBox(height: 12),
                const _Title(S.myComplaints),
                for (final c in controller.complaints) Card(child: _ComplaintTile(c)),
                if (controller.complaintsMore.value)
                  TextButton(onPressed: () => controller.loadComplaints(more: true), child: const Text(S.loadMore)),
              ],
              const SizedBox(height: 8),
              const Center(child: SupportButton()),
            ]),
          );
        }),
        bottomNavigationBar: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
            child: OutlinedButton.icon(
              key: const ValueKey('home-complain'),
              onPressed: () async {
                final text = await askText(context, S.shikayat, hint: S.shikayatHint, minLength: 3);
                if (text != null) await controller.complain(text);
              },
              icon: const Icon(Icons.report_outlined),
              label: const Text(S.shikayat),
            ),
          ),
        ),
      );

  /// "PIN badlo": purana PIN, naya PIN, naya dobara.
  Future<void> _changePin(BuildContext context) async {
    final old = await askText(context, S.oldPin, secret: true, minLength: 4);
    if (old == null || !context.mounted) return;
    final pin = await askText(context, S.newPin, secret: true, minLength: 4, help: S.pinRule);
    if (pin == null || !context.mounted) return;
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) return toast(S.pinRule);
    final again = await askText(context, S.pinConfirmTitle, secret: true, minLength: 4);
    if (again == null) return;
    if (again != pin) return toast(S.pinNotSame);
    await controller.changePin(old, pin);
  }
}

/// Upar rangeen card: Namaste + kul jama + aaj tak baaki.
Widget _hero() {
  final c = Get.find<CustomerHomeController>();
  final baaki = c.baakiPaise;
  return Container(
    padding: const EdgeInsets.all(18),
    decoration: AppDecor.hero(),
    child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text(S.namaste(c.name.value),
          style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
      Text(S.rdCount(c.accounts.length), style: const TextStyle(color: Colors.white70)),
      const SizedBox(height: 14),
      Row(children: [
        Expanded(child: _HeroTile(S.kulJamaLabel, Fmt.rupees(Fmt.paiseToText(c.totalJamaPaise)))),
        const SizedBox(width: 10),
        Expanded(
          child: _HeroTile(S.aajTakBaaki, baaki > 0 ? Fmt.rupees(Fmt.paiseToText(baaki)) : S.sabJama,
              highlight: baaki > 0 ? const Color(0xFFFECACA) : const Color(0xFFBBF7D0)),
        ),
      ]),
      if (c.claimPaise.value > 0) ...[
        const SizedBox(height: 10),
        Text(
            S.statementBaakiAfter(Fmt.rupees(Fmt.paiseToText(c.claimPaise.value)),
                baaki > c.claimPaise.value ? Fmt.rupees(Fmt.paiseToText(baaki - c.claimPaise.value)) : null),
            key: const ValueKey('home-claim'),
            style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w600)),
      ],
    ]),
  );
}

class _HeroTile extends StatelessWidget {
  const _HeroTile(this.label, this.value, {this.highlight = Colors.white});

  final String label;
  final String value;
  final Color highlight;

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(12),
        decoration: BoxDecoration(color: Colors.white.withValues(alpha: 0.14), borderRadius: BorderRadius.circular(16)),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: const TextStyle(color: Colors.white70, fontSize: 12)),
          FittedBox(child: Text(value, style: TextStyle(color: highlight, fontSize: 20, fontWeight: FontWeight.w800))),
        ]),
      );
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => SectionTitle(text);
}

/// Ek shikayat: text, din, jawab (mila ho to).
class _ComplaintTile extends StatelessWidget {
  const _ComplaintTile(this.c);

  final Map<String, dynamic> c;

  @override
  Widget build(BuildContext context) {
    final resolved = c['status'] == 'resolved';
    return ListTile(
      title: Text(c['text'].toString()),
      subtitle: Text([
        Fmt.timeOrDate(DateTime.parse(c['created_at'].toString())),
        if (c['reply'] != null) S.reply(c['reply'].toString()),
      ].join(' · ')),
      trailing: resolved ? const StatusChip.success(S.complaintResolved) : const StatusChip.warn(S.complaintOpen),
    );
  }
}
