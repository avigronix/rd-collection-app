import 'package:get/get.dart';

import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../models/payment.dart';
import '../../models/rd_account.dart';
import '../../widgets/account_card.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/edit_entry_sheet.dart';
import '../../widgets/entry_row.dart';
import '../../widgets/month_calendar.dart';
import '../../widgets/states.dart';
import 'account_controller.dart';

/// RD account (design 03): mahina badlo, calendar, Jama/Yog/Shesh, entries.
class AccountView extends GetView<AccountController> {
  const AccountView({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
    final a = controller.account.value;
    return Scaffold(
      appBar: AppBar(
        title: a == null
            ? const Text(S.rdAccounts)
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('${a.label} · ${Fmt.rupees(a.monthly)}'),
                  Text(
                    '${controller.customer.value?.name ?? ''} · ${S.roz(Fmt.rupees(a.daily)).toLowerCase()}',
                    style: const TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w400),
                  ),
                ],
              ),
        actions: [
          if (a != null)
            IconButton(
              key: const ValueKey('open-qr'),
              onPressed: controller.openQr,
              icon: const Icon(Icons.qr_code_2, color: AppColors.online),
              tooltip: S.qr,
            ),
          if (a != null && controller.isAdmin)
            IconButton(
              key: const ValueKey('edit-account'),
              onPressed: controller.edit,
              icon: const Icon(Icons.edit_outlined),
              tooltip: S.edit,
            ),
        ],
      ),
      body: a == null
          ? (controller.error.value.isEmpty
                ? const SkeletonList(count: 3, height: 120)
                : ErrorState(message: controller.error.value, onRetry: controller.load))
          : RefreshIndicator.adaptive(onRefresh: controller.load, child: _body(context, a)),
      bottomNavigationBar: a == null
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: controller.isCustomer
                    ? OutlinedButton.icon(
                        key: const ValueKey('complain'),
                        onPressed: () => _complain(context),
                        icon: const Icon(Icons.report_outlined),
                        label: const Text(S.shikayat),
                      )
                    : a.isBand && !controller.isAdmin
                    ? const Center(child: StatusChip(S.statusDiscontinued))
                    : FilledButton.icon(
                        key: const ValueKey('account-entry'),
                        onPressed: controller.newEntry,
                        icon: const Icon(Icons.add),
                        label: const Text(S.accountEntry),
                      ),
              ),
            ),
    );
  });

  Widget _body(BuildContext context, RdAccount a) {
    final entries = controller.entries;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        _monthSwitcher(),
        const SizedBox(height: 12),
        Card(
          child: Padding(padding: const EdgeInsets.all(14), child: _calendar()),
        ),
        if (controller.monthSavedAt.value != null)
          Padding(
            padding: const EdgeInsets.only(top: 6),
            child: Text(
              S.oldData(Fmt.timeOrDate(controller.monthSavedAt.value!)),
              style: const TextStyle(fontSize: 12, color: AppColors.cashChipText),
            ),
          ),
        const SizedBox(height: 12),
        _totals(),
        for (final w in a.warnings)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(color: AppColors.cashChip, borderRadius: BorderRadius.circular(14)),
              child: Text(w, style: const TextStyle(color: AppColors.cashChipText)),
            ),
          ),
        const SizedBox(height: 12),
        _details(a),
        const SizedBox(height: 18),
        const Text(
          S.entries,
          style: TextStyle(color: AppColors.muted, fontWeight: FontWeight.w700),
        ),
        const SizedBox(height: 6),
        if (entries.isEmpty)
          const Card(
            child: EmptyState(text: S.noEntries, icon: Icons.receipt_long_outlined),
          )
        else
          Card(
            child: Column(
              children: [
                for (var i = 0; i < entries.length; i++) ...[
                  if (i > 0) const Divider(height: 1, indent: 16, endIndent: 16),
                  EntryRow(
                    entries[i],
                    accountId: controller.id,
                    onTap: controller.isCustomer
                        ? () => _complain(
                            context,
                            about: entries[i].json['id'] as int?,
                            title: S.shikayatAbout(Fmt.rupees(entries[i].amount), Fmt.shortDate(entries[i].receivedOn)),
                          )
                        : () => _changeEntry(context, entries[i]),
                  ),
                ],
              ],
            ),
          ),
        if (controller.hasMoreEntries.value)
          TextButton(onPressed: () => controller.loadEntries(more: true), child: const Text(S.loadMore)),
      ],
    );
  }

  /// Entry par tap: badlo (admin; collector apni cash entry — admin ko cash dene tak), hatao (admin), history.
  /// Sirf sync hui entry; wajah zaroori, audit me jati hai.
  Future<void> _changeEntry(BuildContext context, Payment p) async {
    if (!p.synced || p.json['id'] == null) return toast(S.syncFirst);
    final canEdit = controller.isAdmin || controller.canEditOwn(p);
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (c) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            if (canEdit)
              ListTile(
                key: const ValueKey('edit-entry'),
                leading: const Icon(Icons.edit_outlined),
                title: const Text(S.editEntry),
                onTap: () => Navigator.pop(c, 'edit'),
              ),
            if (controller.isAdmin)
              ListTile(
                key: const ValueKey('delete-entry'),
                leading: const Icon(Icons.delete_outline, color: AppColors.dangerText),
                title: const Text(S.deleteEntry, style: TextStyle(color: AppColors.dangerText)),
                onTap: () => Navigator.pop(c, 'delete'),
              ),
            ListTile(
              key: const ValueKey('entry-history'),
              leading: const Icon(Icons.history),
              title: const Text(S.entryHistory),
              onTap: () => Navigator.pop(c, 'history'),
            ),
          ],
        ),
      ),
    );
    if (action == null || !context.mounted) return;
    switch (action) {
      case 'delete':
        final reason = await askText(context, S.deleteReason, minLength: 3);
        if (reason != null) await controller.deleteEntry(p, reason);
      case 'history':
        final rows = await controller.history(p);
        if (rows != null && context.mounted) await entryHistorySheet(context, rows);
      default:
        final body = await editEntrySheet(context, p,
            full: controller.isAdmin, head: controller.customer.value?.name ?? '', holders: controller.holders);
        if (body != null) await controller.editEntry(p, body);
    }
  }

  Future<void> _complain(BuildContext context, {int? about, String title = S.shikayat}) async {
    final text = await askText(context, title, hint: S.shikayatHint, minLength: 3);
    if (text != null) await controller.complain(text, paymentId: about);
  }

  Widget _monthSwitcher() {
    final m = controller.month.value;
    return Container(
      padding: const EdgeInsets.all(4),
      decoration: BoxDecoration(color: AppColors.neutralChip, borderRadius: BorderRadius.circular(16)),
      child: Row(
        children: [
          Expanded(
            child: TextButton(
              key: const ValueKey('prev-month'),
              onPressed: controller.canPrev ? () => controller.changeMonth(-1) : null,
              child: Text('‹ ${Fmt.monthLabel(DateTime(m.year, m.month - 1), year: false)}'),
            ),
          ),
          Expanded(
            child: Container(
              height: 44,
              alignment: Alignment.center,
              decoration: BoxDecoration(color: AppColors.card, borderRadius: BorderRadius.circular(12)),
              child: Text(Fmt.monthLabel(m), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
            ),
          ),
          Expanded(
            child: TextButton(
              key: const ValueKey('next-month'),
              onPressed: controller.canNext ? () => controller.changeMonth(1) : null,
              child: Text('${Fmt.monthLabel(DateTime(m.year, m.month + 1), year: false)} ›'),
            ),
          ),
        ],
      ),
    );
  }

  Widget _calendar() {
    if (controller.monthData.value != null) {
      final online = controller.monthOnlinePaise;
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        MonthCalendar(days: controller.days, onTapDay: controller.showDay),
        if (online > 0) ...[
          const SizedBox(height: 8),
          Text(S.onlineCalendarNote(Fmt.rupees(Fmt.paiseToText(online))),
              key: const ValueKey('online-note'), style: const TextStyle(color: AppColors.onlineChipText, fontSize: 13)),
        ],
      ]);
    }
    if (controller.monthError.value.isNotEmpty) {
      return ErrorState(message: controller.monthError.value, onRetry: controller.loadMonth);
    }
    return const SizedBox(height: 260, child: Center(child: CircularProgressIndicator.adaptive()));
  }

  Widget _totals() {
    var d = controller.monthData.value;
    final a = controller.account.value!;
    if (d == null && controller.monthKey == Fmt.apiMonth(Fmt.todayIndia())) {
      // calendar nahi aaya (net nahi): is mahine ke jod account me hain
      d = {'jama': a.monthJama, 'yog': a.monthYog, 'shesh': a.monthShesh};
    }
    final shesh = Fmt.toPaise((d?['shesh'] ?? '0').toString()) ?? 0;
    if (a.oldInstallments > 0 &&
        a.duesFrom.length >= 7 &&
        controller.monthKey.compareTo(a.duesFrom.substring(0, 7)) < 0) {
      // purana khata: ye mahina app se pehle jama ho chuka (yahan entry nahi hoti)
      return Container(
        key: const ValueKey('month-prepaid'),
        width: double.infinity,
        padding: const EdgeInsets.all(14),
        decoration: AppDecor.tint(AppColors.emerald),
        child: Text(
          '${S.monthPrepaid} · ${S.entryStartsFrom(Fmt.date(a.duesFrom))}',
          style: const TextStyle(color: AppColors.successText, fontWeight: FontWeight.w600),
        ),
      );
    }
    return Row(
      children: [
        Expanded(child: _Tile(S.jama, d == null ? '—' : Fmt.rupees(d['jama']))),
        const SizedBox(width: 8),
        Expanded(child: _Tile(S.yog, d == null ? '—' : Fmt.rupees(d['yog']))),
        const SizedBox(width: 8),
        Expanded(child: _Tile(S.shesh, d == null ? '—' : Fmt.rupees(d['shesh']), danger: shesh > 0)),
      ],
    );
  }

  Widget _details(RdAccount a) => Card(
    child: Padding(
      padding: const EdgeInsets.all(14),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 6,
            runSpacing: 6,
            children: [
              AccountCard.statusChip(a),
              if (a.installmentsDone.isNotEmpty) StatusChip(S.kisht(a.installmentsDone)),
              StatusChip(AccountCard.kulJamaText(a)),
              if (a.baakiPaise > 0) StatusChip.danger(S.baaki(Fmt.rupees(a.baaki))),
              if (a.advancePaise > 0) StatusChip.success(S.advance(Fmt.rupees(a.advance))),
              if (a.poNoMissing && !controller.isCustomer) const StatusChip.warn(S.poNoMissing),
            ],
          ),
          const SizedBox(height: 10),
          _kv(S.poAccountNo, a.poAccountNo ?? '—'),
          _kv(S.aslaasNo, a.aslaasNo ?? '—'),
          _kv(S.postOfficeName, a.postOfficeName ?? '—'),
          _kv(S.openingDate, Fmt.date(a.openingDate)),
          _kv(S.maturityDate, Fmt.date(a.maturityDate)),
          if (a.oldInstallments > 0) _kv(S.oldInstallmentsShort, '${a.oldInstallments}'),
          if (a.oldInstallments > 0) _kv(S.entryFromLabel, Fmt.date(a.duesFrom)),
        ],
      ),
    ),
  );

  static Widget _kv(String k, String v) => Padding(
    padding: const EdgeInsets.symmetric(vertical: 3),
    child: Row(
      children: [
        Expanded(
          child: Text(k, style: const TextStyle(color: AppColors.muted)),
        ),
        Text(v, style: const TextStyle(fontWeight: FontWeight.w600)),
      ],
    ),
  );
}

class _Tile extends StatelessWidget {
  const _Tile(this.label, this.value, {this.danger = false});

  final String label;
  final String value;
  final bool danger;

  @override
  Widget build(BuildContext context) => Container(
    padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 6),
    decoration: BoxDecoration(
      color: danger ? const Color(0xFFFEF2F2) : AppColors.card,
      borderRadius: BorderRadius.circular(16),
      border: Border.all(color: danger ? AppColors.dayChhoota : AppColors.border),
    ),
    child: Column(
      children: [
        Text(label, style: TextStyle(color: danger ? AppColors.dangerText : AppColors.muted)),
        const SizedBox(height: 2),
        FittedBox(
          child: Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.w800,
              color: danger ? AppColors.dangerText : AppColors.text,
            ),
          ),
        ),
      ],
    ),
  );
}
