import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/brand.dart';
import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/avatar.dart';
import '../../widgets/loading_button.dart';
import '../../widgets/states.dart';
import '../../widgets/section_title.dart';
import 'entry_controller.dart';

/// Nayi Entry (design 04): amount bada, cash/online, vasuli wala, kab mila, kis period ka, hisaab, Save.
class EntryView extends GetView<EntryController> {
  const EntryView({super.key});

  @override
  Widget build(BuildContext context) => Obx(() {
        final a = controller.account.value;
        return Scaffold(
          appBar: AppBar(
            leading: IconButton(icon: const Icon(Icons.close), onPressed: Get.back, tooltip: S.back),
            title: const Text(S.newEntry),
          ),
          body: a == null
              ? (controller.error.value.isEmpty
                  ? const SkeletonList(count: 3, height: 120)
                  : ErrorState(message: controller.error.value))
              : ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
                  _header(context),
                  const SizedBox(height: 12),
                  if (controller.blocked)
                    const Card(child: EmptyState(text: S.bandNoEntry, icon: Icons.block))
                  else ...[
                    _amountCard(context),
                    if (controller.isAdmin) ...[const SizedBox(height: 12), _periodCard()],
                    const SizedBox(height: 12),
                    _previewBox(),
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
          bottomNavigationBar: a == null || controller.blocked ? null : _buttons(),
        );
      });

  Widget _header(BuildContext context) {
    final a = controller.account.value!;
    final c = controller.customer.value;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(children: [
          Avatar(initials: c?.initials ?? '?'),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(c?.name ?? '', style: Theme.of(context).textTheme.titleMedium),
              Text(
                '${a.qrCode} · ${S.roz(Fmt.rupees(a.daily)).toLowerCase()} · '
                '${Fmt.monthLabel(Fmt.todayIndia(), year: false)} ${S.baaki(Fmt.rupees(a.baaki))}',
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
          ]),
        ),
      );

  Future<void> _pickReceived(BuildContext context) async {
    final today = Fmt.todayIndia();
    final opening = DateTime.tryParse(controller.account.value!.openingDate) ?? DateTime(today.year - 5);
    final d = await showDatePicker(
      context: context,
      initialDate: controller.receivedOn.value,
      firstDate: opening.isAfter(today) ? today : opening,
      lastDate: today,
      helpText: S.receivedOn,
    );
    if (d != null) {
      controller.receivedOn.value = d;
      controller.changed();
    }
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

  Widget _periodCard() {
    final p = controller.period.value;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const _Label(S.periodLabel),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: SegmentedButton<String>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 'auto', label: Text(S.periodAuto)),
                ButtonSegment(value: 'dates', label: Text(S.periodDates)),
                ButtonSegment(value: 'full_month', label: Text(S.periodFullMonth)),
                ButtonSegment(value: 'month', label: Text(S.periodMonth)),
              ],
              selected: {p},
              onSelectionChanged: (v) => controller.setPeriod(v.first),
            ),
          ),
          if (p == 'auto') ...[
            const SizedBox(height: 10),
            const Text(S.periodAutoHelp, style: TextStyle(fontSize: 13)),
          ],
          if (p == 'dates') ...[const SizedBox(height: 12), _datePicker()],
          if (p == 'month') ...[const SizedBox(height: 12), _monthPicker()],
          const SizedBox(height: 10),
          const Text(S.advanceNote, style: TextStyle(color: AppColors.muted, fontSize: 13)),
        ]),
      ),
    );
  }

  /// Mahine ke din: chuno/hatao. Account khulne se pehle aur advance limit ke baad ke din band.
  Widget _datePicker() {
    final m = controller.datesMonth.value;
    final a = controller.account.value!;
    final from = DateTime.parse(a.duesFrom);
    final today = Fmt.todayIndia();
    final limit = DateTime(today.year, today.month + 2, 0);
    final last = DateTime(m.year, m.month + 1, 0).day;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      const Text(S.datesHelp, style: TextStyle(fontSize: 13)),
      Row(children: [
        IconButton(onPressed: () => controller.moveDatesMonth(-1), icon: const Icon(Icons.chevron_left)),
        Expanded(child: Center(child: Text(Fmt.monthLabel(m), style: const TextStyle(fontWeight: FontWeight.w700)))),
        IconButton(onPressed: () => controller.moveDatesMonth(1), icon: const Icon(Icons.chevron_right)),
      ]),
      GridView.count(
        crossAxisCount: 7,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        mainAxisSpacing: 6,
        crossAxisSpacing: 6,
        children: [
          for (var d = 1; d <= last; d++)
            Builder(builder: (_) {
              final day = DateTime(m.year, m.month, d);
              final ok = !day.isBefore(from) && !day.isAfter(limit);
              final on = controller.dates.contains(day);
              return Material(
                color: on ? Brand.primary : (ok ? AppColors.dayPoora : AppColors.dayAage),
                borderRadius: BorderRadius.circular(10),
                child: InkWell(
                  borderRadius: BorderRadius.circular(10),
                  onTap: ok ? () => controller.toggleDate(day) : null,
                  child: Center(
                    child: Text('$d',
                        style: TextStyle(
                            fontWeight: FontWeight.w700,
                            color: on ? Colors.white : (ok ? AppColors.text : AppColors.muted))),
                  ),
                ),
              );
            }),
        ],
      ),
      const SizedBox(height: 8),
      Text(S.datesPicked(controller.dates.length), style: const TextStyle(fontWeight: FontWeight.w700)),
      Wrap(spacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: [
        TextButton.icon(
          key: const ValueKey('dates-up-to-today'),
          onPressed: controller.pickUpToToday,
          icon: const Icon(Icons.done_all),
          label: const Text(S.datesUpToToday),
        ),
        if (controller.dates.isNotEmpty) TextButton(onPressed: controller.clearDates, child: const Text(S.datesClear)),
      ]),
    ]);
  }

  Widget _monthPicker() {
    final a = controller.account.value!;
    final from = DateTime.parse(a.duesFrom);
    final today = Fmt.todayIndia();
    final months = <DateTime>[];
    for (var m = DateTime(from.year, from.month); !m.isAfter(DateTime(today.year, today.month + 1));
        m = DateTime(m.year, m.month + 1)) {
      months.add(m);
    }
    return DropdownButtonFormField<DateTime>(
      key: const ValueKey('pick-month'),
      initialValue: controller.pickedMonth.value,
      decoration: const InputDecoration(labelText: S.pickMonthLabel),
      items: [for (final m in months.reversed) DropdownMenuItem(value: m, child: Text(Fmt.monthLabel(m)))],
      onChanged: (v) {
        controller.pickedMonth.value = v;
        controller.changed();
      },
    );
  }

  Widget _previewBox() {
    final err = controller.previewError.value;
    final text = controller.preview.value;
    if (err.isEmpty && text.isEmpty) return const SizedBox.shrink();
    final bad = err.isNotEmpty;
    return Container(
      key: const ValueKey('preview'),
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: bad ? AppColors.dangerChip : const Color(0xFFE6F4EF),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        if (text.isNotEmpty)
          Row(children: [
            const Icon(Icons.check, color: Brand.primary, size: 20),
            const SizedBox(width: 8),
            Expanded(
                child: Text(text,
                    style: const TextStyle(fontWeight: FontWeight.w700, color: Brand.primaryDark, fontSize: 15))),
          ]),
        if (bad) ...[
          if (text.isNotEmpty) const SizedBox(height: 6),
          Text(err, style: const TextStyle(color: AppColors.dangerText, fontWeight: FontWeight.w600)),
        ],
        if (controller.needsConfirm.value && controller.extraText.isNotEmpty) ...[
          const SizedBox(height: 6),
          Text(controller.extraText, style: const TextStyle(color: AppColors.cashChipText)),
        ],
        if (controller.previewOffline.value && text != S.previewLater) ...[
          const SizedBox(height: 6),
          const Text(S.previewGuess, style: TextStyle(color: AppColors.muted, fontSize: 12)),
        ],
      ]),
    );
  }

  Widget _buttons() {
    final channel = controller.customer.value?.messageChannel ?? 'whatsapp';
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          // wahi galti upar hisaab ke dabbe me dikh rahi ho to neeche dobara nahi
          if (controller.error.value.isNotEmpty && controller.error.value != controller.previewError.value)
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
