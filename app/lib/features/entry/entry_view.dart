import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/brand.dart';
import '../../core/formatters.dart';
import '../../core/hisaab.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/avatar.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/month_calendar.dart';
import '../../widgets/states.dart';
import '../../widgets/section_title.dart';
import 'entry_controller.dart';

/// Nayi Entry (design 04) — customer ki: amount bada, cash/online + collector (admin), kab mila (collector: aaj),
/// hisaab text, live calendar (adhoora = aadha hara/aadha laal) + adhoore din ki list, Save.
class EntryView extends GetView<EntryController> {
  const EntryView({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
        final ready = controller.loaded.value;
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(icon: const Icon(Icons.close), onPressed: Get.back, tooltip: S.back),
            title: const Text(S.newEntry),
          ),
          body: !ready
              ? (controller.error.value.isEmpty || controller.customer.value != null
                  ? const SkeletonList(count: 3, height: 120)
                  : ErrorState(message: controller.error.value))
              : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
                  _header(context),
                  const SizedBox(height: 12),
                  if (controller.blocked)
                    Card(
                        child: EmptyState(
                            text: controller.accounts.isEmpty ? S.noAccountsEntry : S.bandNoEntry, icon: Icons.block))
                  else ...[
                    _amountCard(context),
                    const SizedBox(height: 12),
                    _previewBox(),
                    const SizedBox(height: 12),
                    _calendarCard(),
                    if (controller.needReason) ...[
                      const SizedBox(height: 12),
                      TextField(
                        key: const ValueKey('reason'),
                        controller: controller.reason,
                        decoration: const InputDecoration(labelText: S.bandReason),
                      ),
                    ],
                    const SizedBox(height: 12),
                    TextField(
                      key: const ValueKey('note'),
                      controller: controller.note,
                      decoration: const InputDecoration(labelText: S.noteLabel),
                    ),
                  ],
                ]),
          bottomNavigationBar: !ready || controller.blocked ? null : _buttons(),
        );
      });

  Widget _header(BuildContext context) {
    final c = controller.customer.value!;
    final open = controller.openAccounts;
    final baaki = open.fold(0, (s, a) => s + a.baakiPaise);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Avatar(initials: c.initials),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c.name, style: Theme.of(context).textTheme.titleMedium),
              Text(
                [
                  if (c.qrCode.isNotEmpty) c.qrCode,
                  S.khateCount(open.length),
                  '${S.aajTakBaaki} ${Fmt.rupees(Fmt.paiseToText(baaki))}',
                ].join(' · '),
                style: const TextStyle(color: AppColors.muted),
              ),
            ]),
          ),
        ]),
      ),
    );
  }

  Widget _amountCard(BuildContext context) => Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const _Label(S.amount),
            TextField(
              key: const ValueKey('amount'),
              controller: controller.amount,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(decimal: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9.]'))],
              style: const TextStyle(fontSize: 40, fontWeight: FontWeight.w800),
              decoration: const InputDecoration(
                prefixText: '₹ ',
                prefixStyle: TextStyle(fontSize: 32, fontWeight: FontWeight.w700, color: AppColors.text),
                filled: false,
                border: UnderlineInputBorder(),
                enabledBorder: UnderlineInputBorder(borderSide: BorderSide(color: Brand.primary, width: 2)),
                focusedBorder: UnderlineInputBorder(borderSide: BorderSide(color: Brand.primary, width: 3)),
              ),
            ),
            if (controller.isAdmin) ...[
              const SizedBox(height: 14),
              Row(children: [
                Expanded(
                  child: _toggle(S.cash, Icons.payments_outlined, AppColors.amber, controller.mode.value == 'cash',
                      () => controller.setMode('cash')),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _toggle(S.online, Icons.qr_code_2, AppColors.indigo, controller.mode.value == 'online',
                      () => controller.setMode('online')),
                ),
              ]),
              if (controller.mode.value == 'cash') ...[
                const SizedBox(height: 14),
                const _Label(S.collectorLabel),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  for (final u in controller.collectors)
                    ChoiceChip(
                      label: Text(u['name'] as String),
                      selected: controller.collectedBy.value == u['id'],
                      onSelected: (_) => controller.collectedBy.value = u['id'] as int,
                    ),
                  ChoiceChip(
                    label: const Text(S.khud),
                    selected: controller.collectedBy.value == null,
                    onSelected: (_) => controller.collectedBy.value = null,
                  ),
                ]),
              ],
            ],
            if (controller.payers.isNotEmpty) ...[
              const SizedBox(height: 14),
              const _Label(S.paidByLabel),
              Wrap(spacing: 8, runSpacing: 8, children: [
                ChoiceChip(
                  key: const ValueKey('paid-by-head'),
                  label: Text(controller.customer.value?.name ?? ''),
                  selected: controller.paidBy.value == null,
                  onSelected: (_) => controller.paidBy.value = null,
                ),
                for (final n in controller.payers)
                  ChoiceChip(
                    key: ValueKey('paid-by-$n'),
                    label: Text(n),
                    selected: controller.paidBy.value == n,
                    onSelected: (_) => controller.paidBy.value = n,
                  ),
              ]),
            ],
            const Divider(height: 28),
            InkWell(
              key: const ValueKey('received-on'),
              onTap: controller.isAdmin ? () => _pickReceived(context) : null,
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(children: [
                  const Expanded(child: Text(S.receivedOn)),
                  Text(
                    controller.isToday
                        ? S.todayDate('${Fmt.shortDate(controller.receivedOn.value)} ${controller.receivedOn.value.year}')
                        : Fmt.date(controller.receivedOn.value),
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  if (controller.isAdmin) const Icon(Icons.chevron_right, color: AppColors.muted),
                ]),
              ),
            ),
            if (!controller.isAdmin)
              const Text(S.collectorTodayOnly, style: TextStyle(color: AppColors.muted, fontSize: 12)),
          ]),
        ),
      );

  Future<void> _pickReceived(BuildContext context) async {
    final today = Fmt.todayIndia();
    final d = await showDatePicker(
      context: context,
      initialDate: controller.receivedOn.value,
      firstDate: DateTime(today.year - 6),
      lastDate: today,
      helpText: S.receivedOn,
    );
    if (d != null) controller.receivedOn.value = d;
  }

  /// Cash (amber) / Online (indigo): chuna hua bhara rang, doosra halka.
  Widget _toggle(String label, IconData icon, Color color, bool on, VoidCallback tap) => on
      ? FilledButton.icon(
          onPressed: tap,
          style: FilledButton.styleFrom(backgroundColor: color),
          icon: Icon(icon),
          label: Text(label),
        )
      : OutlinedButton.icon(
          onPressed: tap,
          style: OutlinedButton.styleFrom(foregroundColor: color, backgroundColor: color.withValues(alpha: 0.06)),
          icon: Icon(icon),
          label: Text(label),
        );

  /// Kis khate me kitna: upar "Roz kul", phir har khata alag line (naam, din, ₹). Saari kisht se zyada => peeli.
  Widget _previewBox() {
    final split = controller.split;
    final daily = controller.dailyParts;
    final extra = controller.amountPaise == null ? 0 : (controller.result.value?.extra ?? 0);
    String rs(int p) => Fmt.rupees(Fmt.paiseToText(p));
    const muted = TextStyle(color: AppColors.muted, fontSize: 12);
    return Container(
      key: const ValueKey('preview'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: AppColors.brandSoft, borderRadius: BorderRadius.circular(14)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (daily.length > 1)
          Text(
            S.rozKul(rs(daily.fold(0, (s, d) => s + d.$2)), daily.map((d) => '${d.$1.label} ${rs(d.$2)}').join(' + ')),
            key: const ValueKey('roz-kul'),
            style: const TextStyle(fontWeight: FontWeight.w600, color: Brand.primaryDark),
          ),
        for (final a in controller.notStarted) Text(S.startsOn(a.label, Fmt.date(a.duesFrom)), style: muted),
        if (daily.length > 1 || controller.notStarted.isNotEmpty) const SizedBox(height: 10),
        if (split.isEmpty && extra == 0)
          const Text(S.ruleHelp, style: TextStyle(fontSize: 13))
        else ...[
          const Text(S.splitTitle, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w700, color: AppColors.muted)),
          for (final (acc, days, paise) in split)
            Padding(
              key: ValueKey('split-${acc.id}'),
              padding: const EdgeInsets.only(top: 8),
              child: Row(children: [
                const Icon(Icons.check_circle, color: Brand.primary, size: 20),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(acc.label, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15)),
                    Text(days, style: muted),
                  ]),
                ),
                Text(rs(paise),
                    style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 17, color: Brand.primaryDark)),
              ]),
            ),
          if (extra > 0) ...[
            const SizedBox(height: 8),
            Text(S.extraWarn(rs(extra)), style: const TextStyle(color: AppColors.cashChipText, fontWeight: FontWeight.w600)),
          ],
          const SizedBox(height: 8),
          const Text(S.previewGuess, style: muted),
        ],
      ]),
    );
  }

  /// Live calendar: amount likhte hi din bharte dikhte hain. Kai khate => chip se khata chuno.
  Widget _calendarCard() {
    final days = controller.calendarDays;
    final partial = Hisaab.partialDays(days);
    final m = controller.shownMonth.value;
    return Card(
      key: const ValueKey('calendar-card'),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Label(S.calendarLive),
          if (controller.accounts.length > 1)
            Wrap(spacing: 8, runSpacing: 6, children: [
              for (final a in controller.accounts)
                ChoiceChip(
                  key: ValueKey('cal-acc-${a.id}'),
                  label: Text(a.isBand ? '${a.label} · ${S.band}' : a.label),
                  selected: controller.shownAccount.value == a.id,
                  onSelected: (_) => controller.showAccount(a.id),
                ),
            ]),
          Row(children: [
            IconButton(
                key: const ValueKey('cal-prev'),
                onPressed: () => controller.moveMonth(-1),
                icon: const Icon(Icons.chevron_left),
                tooltip: S.back),
            Expanded(child: Center(child: Text(Fmt.monthLabel(m), style: const TextStyle(fontWeight: FontWeight.w700)))),
            IconButton(
                key: const ValueKey('cal-next'),
                onPressed: () => controller.moveMonth(1),
                icon: const Icon(Icons.chevron_right)),
          ]),
          MonthCalendar(days: days),
          if (days.any((d) => d['new'] == true))
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Text(S.newDays, style: TextStyle(color: AppColors.muted, fontSize: 12)),
            ),
          if (partial.isNotEmpty) ...[
            const SizedBox(height: 12),
            const _Label(S.partialTitle),
            for (final p in partial)
              Padding(
                key: ValueKey('partial-${p['date']}'),
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  SizedBox(width: 56, child: Text(Fmt.shortDate(p['date']), style: const TextStyle(fontWeight: FontWeight.w700))),
                  Expanded(
                    child: Text(S.partialRow(Fmt.rupees(p['due']), Fmt.rupees(p['paid']), Fmt.rupees(p['baaki'])),
                        style: const TextStyle(fontSize: 13)),
                  ),
                ]),
              ),
          ],
        ]),
      ),
    );
  }

  Widget _buttons() {
    final channel = controller.customer.value?.messageChannel ?? 'whatsapp';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          if (controller.error.value.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Text(controller.error.value,
                  key: const ValueKey('entry-error'), style: const TextStyle(color: AppColors.dangerText)),
            ),
          LoadingButton(
            key: const ValueKey('save-send'),
            label: S.saveAndSend(channel),
            loading: controller.saving.value,
            onPressed: () => controller.save(send: true),
          ),
          TextButton(
            key: const ValueKey('save-only'),
            onPressed: controller.saving.value ? null : () => controller.save(send: false),
            child: const Text(S.saveOnly),
          ),
        ]),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => SectionTitle(text, padding: const EdgeInsets.only(bottom: 8));
}
