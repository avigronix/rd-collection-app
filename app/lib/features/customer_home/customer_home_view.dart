import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/account_card.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/home_placeholder.dart';
import '../../widgets/states.dart';
import 'customer_home_controller.dart';

/// Customer ka ghar: mere RD account (tap => calendar + entries + QR), meri shikayat, "Shikayat karein".
class CustomerHomeView extends GetView<CustomerHomeController> {
  const CustomerHomeView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          title: Obx(() => Text(controller.name.value.isEmpty ? S.roleCustomer : S.namaste(controller.name.value))),
          actions: const [LogoutButton()],
        ),
        body: Obx(() {
          if (controller.loading.value) return const SkeletonList(count: 3, height: 120);
          if (controller.error.value.isNotEmpty) return ErrorState(message: controller.error.value, onRetry: controller.load);
          return RefreshIndicator.adaptive(
            onRefresh: controller.load,
            child: ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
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
}

class _Title extends StatelessWidget {
  const _Title(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: Text(text.toUpperCase(), style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700)),
      );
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
