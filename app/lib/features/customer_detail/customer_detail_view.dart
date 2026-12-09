import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/customer.dart';
import '../../models/rd_account.dart';
import '../../widgets/account_card.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/avatar.dart';
import '../../widgets/states.dart';
import '../../widgets/section_title.dart';
import '../../widgets/icon_bubble.dart';
import 'customer_detail_controller.dart';

/// Customer ka page (design 02): upar card, RD accounts, passbook/SB/location, statement link.
class CustomerDetailView extends GetView<CustomerDetailController> {
  const CustomerDetailView({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
        final c = controller.customer.value;
        return Scaffold(
          appBar: AppBar(title: const Text(S.customers), actions: [
            if (controller.isAdmin && c != null)
              IconButton(
                  key: const ValueKey('edit-customer'),
                  onPressed: controller.edit,
                  icon: const Icon(Icons.edit_outlined),
                  tooltip: S.edit),
            if (controller.isAdmin && c != null)
              PopupMenuButton<String>(
                key: const ValueKey('customer-menu'),
                onSelected: (_) async {
                  if (await confirmDialog(context, S.newShareLinkWarn)) controller.shareStatementLink(newLink: true);
                },
                itemBuilder: (_) => const [PopupMenuItem(value: 'new-link', child: Text(S.newShareLink))],
              ),
          ]),
          body: c == null
              ? (controller.error.value.isEmpty
                  ? const SkeletonList(count: 3, height: 120)
                  : ErrorState(message: controller.error.value, onRetry: controller.load))
              : RefreshIndicator.adaptive(onRefresh: controller.refreshFromServer, child: _body(context, c)),
          bottomNavigationBar: c == null
              ? null
              : SafeArea(
                  child: Padding(
                    padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                    child: Row(children: [
                      if (controller.isAdmin) ...[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: controller.sharing.value ? null : controller.shareStatementLink,
                            icon: const Icon(Icons.link),
                            label: const Text(S.statementLink),
                          ),
                        ),
                        const SizedBox(width: 10),
                      ],
                      if (controller.entryAccounts.isNotEmpty)
                        Expanded(
                          child: FilledButton.icon(
                            key: const ValueKey('customer-entry'),
                            onPressed: () => _startEntry(context),
                            icon: const Icon(Icons.add),
                            label: const Text(S.addEntry),
                          ),
                        ),
                    ]),
                  ),
                ),
        );
      });

  Widget _body(BuildContext context, Customer c) {
    final accounts = controller.accounts;
    return ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Row(children: [
              Avatar(initials: c.initials, size: 56),
              const SizedBox(width: 14),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(c.name, style: Theme.of(context).textTheme.headlineSmall),
                  Text(c.mobileText, style: const TextStyle(color: AppColors.muted)),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              c.messageChannel == 'sms' ? const StatusChip.online(S.sms) : const StatusChip.success(S.whatsapp),
              if (c.collectorName != null) StatusChip.warn(S.collectorChip(c.collectorName!)),
              StatusChip(S.rdCount(accounts.length)),
              if (c.loginEnabled) const StatusChip(S.loginOn),
            ]),
          ]),
        ),
      ),
      const SizedBox(height: 18),
      SectionTitle(
        '${S.rdAccounts} · ${Fmt.monthLabel(Fmt.todayIndia(), year: false)}',
        padding: const EdgeInsets.fromLTRB(2, 0, 0, 0),
        action: controller.isAdmin
            ? TextButton.icon(
                key: const ValueKey('new-account'),
                onPressed: controller.newAccount,
                icon: const Icon(Icons.add),
                label: const Text(S.newRd))
            : null,
      ),
      const SizedBox(height: 6),
      if (accounts.isEmpty) const EmptyState(text: S.noAccounts, icon: Icons.savings_outlined),
      for (final a in accounts) ...[
        AccountCard(account: a, onTap: () => controller.openAccount(a)),
        const SizedBox(height: 10),
      ],
      const SizedBox(height: 8),
      Card(
        child: Column(children: [
          if ((c.address ?? '').isNotEmpty) _InfoRow(S.address, c.address!, Icons.home_work_outlined, AppColors.indigo),
          if (c.dob != null) _InfoRow(S.dob, Fmt.date(c.dob), Icons.cake_outlined, AppColors.rose),
          _InfoRow(S.rdPassbook, c.rdPassbookWith ?? '—', Icons.menu_book_outlined, AppColors.violet),
          _InfoRow(S.sbAccount, _sbText(c), Icons.account_balance_outlined, AppColors.sky),
          if (c.aadhaarLast4 != null)
            _InfoRow(S.aadhaar, S.aadhaarMasked(c.aadhaarLast4!), Icons.badge_outlined, AppColors.orange),
          _locationRow(c),
          if (controller.isAdmin && controller.payersLoaded.value) _payersRow(context),
          if (controller.isAdmin)
            ListTile(
              key: const ValueKey('customer-pin'),
              leading: const IconBubble(Icons.pin_outlined, AppColors.indigo, size: 36),
              title: const Text(S.customerPin),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _askPin(context),
            ),
          if ((c.notes ?? '').isNotEmpty) _InfoRow(S.notes, c.notes!, Icons.sticky_note_2_outlined, AppColors.amber),
        ]),
      ),
    ]);
  }

  Future<void> _askPin(BuildContext context) async {
    final pin = await askText(context, S.customerPin, hint: S.customerPinHint, minLength: 4, secret: true);
    if (pin == null) return;
    if (!RegExp(r'^\d{4}$').hasMatch(pin)) return toast(S.customerPinHint);
    await controller.setPin(pin);
  }

  Future<void> _startEntry(BuildContext context) async {
    final list = controller.entryAccounts;
    if (list.length == 1) return controller.newEntry(list.first);
    final picked = await showModalBottomSheet<RdAccount>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: ListView(shrinkWrap: true, children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(20, 0, 20, 8),
            child: Text(S.pickAccount, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
          ),
          for (final a in list)
            ListTile(
              title: Text('${a.qrCode} · ${Fmt.rupees(a.monthly)}${S.perMonth}'),
              subtitle: Text(S.roz(Fmt.rupees(a.daily))),
              trailing: a.baakiPaise > 0
                  ? Text(S.baaki(Fmt.rupees(a.baaki)), style: const TextStyle(color: AppColors.dangerText))
                  : null,
              onTap: () => Navigator.pop(c, a),
            ),
        ]),
      ),
    );
    if (picked != null) await controller.newEntry(picked);
  }

  static String _sbText(Customer c) {
    if (c.sbStatus == null) return '—';
    return [c.sbStatus!, if ((c.sbAccountNo ?? '').isNotEmpty) c.sbAccountNo!, if (c.sbPassbookWith != null) c.sbPassbookWith!]
        .join(' · ');
  }

  Widget _locationRow(Customer c) => ListTile(
        leading: const IconBubble(Icons.home_outlined, AppColors.emerald, size: 36),
        title: const Text(S.homeLocation),
        isThreeLine: true,
        // number (lat/lng) dikhane ka fayda nahi: sirf "save hai" + kis kaam ki hai
        subtitle: Text('${c.hasLocation ? S.locationIsSaved : S.locationNone}\n${S.locationHelp}'),
        trailing: !controller.canSaveLocation
            ? const Icon(Icons.check_circle, color: AppColors.successText)
            : controller.savingLocation.value
                ? const SizedBox(width: 24, height: 24, child: CircularProgressIndicator.adaptive(strokeWidth: 2.5))
                : TextButton(
                    key: const ValueKey('save-location'),
                    onPressed: () async {
                      if (c.hasLocation && !await confirmDialog(Get.context!, S.locationConfirmChange)) return;
                      controller.saveLocation();
                    },
                    child: Text(c.hasLocation ? S.locationChange : S.locationSave),
                  ),
      );

  Widget _payersRow(BuildContext context) {
    final p = controller.payers;
    return Column(children: [
      ListTile(
        leading: const IconBubble(Icons.qr_code_2, AppColors.indigo, size: 36),
        title: const Text(S.payers),
        trailing: Text(S.payersCount(p.length), style: const TextStyle(fontWeight: FontWeight.w600)),
      ),
      for (final e in p)
        ListTile(
          dense: true,
          contentPadding: const EdgeInsets.only(left: 68, right: 8),
          title: Text('${e['payer_name'] ?? '—'}'),
          subtitle: Text('${e['payer_bank'] ?? ''} · ${e['payer_vpa_masked'] ?? ''}'),
          trailing: IconButton(
            key: ValueKey('forget-payer-${e['id']}'),
            tooltip: S.payerForget,
            icon: const Icon(Icons.link_off, color: AppColors.dangerText),
            onPressed: () async {
              if (await confirmDialog(context, '${S.payerForget}\n${S.payerForgetHelp}')) controller.forgetPayer(e);
            },
          ),
        ),
    ]);
  }
}

class _InfoRow extends StatelessWidget {
  const _InfoRow(this.label, this.value, this.icon, this.color);

  final String label;
  final String value;
  final IconData icon;
  final Color color;

  @override
  Widget build(BuildContext context) => ListTile(
        leading: IconBubble(icon, color, size: 36),
        title: Text(label),
        trailing: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 180),
          child: Text(value,
              textAlign: TextAlign.end,
              style: value == '—'
                  ? const TextStyle(color: AppColors.muted)
                  : const TextStyle(color: AppColors.text, fontWeight: FontWeight.w600)),
        ),
      );
}
