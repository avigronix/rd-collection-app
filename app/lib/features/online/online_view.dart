import 'package:get/get.dart';

import '../../core/brand.dart';
import '../../core/formatters.dart';
import '../../core/strings.dart';
import '../../core/theme.dart';
import '../../core/ui.dart';
import '../../widgets/customer_picker.dart';
import '../../widgets/ask_dialog.dart';
import '../../widgets/avatar.dart';
import '../../widgets/paginated_list.dart';
import '../../widgets/states.dart';
import 'online_controller.dart';

/// "Online aaya" (HDFC statement se): upload, ginti ki patti, tabs Baaki / Juda / RD nahi, din band ✓.
class OnlineView extends GetView<OnlineController> {
  const OnlineView({super.key});

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(
          toolbarHeight: 68,
          title: const Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(S.onlineTitle),
            Text(S.onlineSub, style: TextStyle(fontSize: 13, color: AppColors.muted, fontWeight: FontWeight.w400)),
          ]),
          actions: [
            Padding(
              padding: const EdgeInsets.only(right: 12),
              child: Obx(() => OutlinedButton.icon(
                    key: const ValueKey('upload'),
                    style: OutlinedButton.styleFrom(minimumSize: const Size(0, 44)),
                    onPressed: controller.busy.value ? null : () => _upload(context),
                    icon: controller.busy.value
                        ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.upload_outlined),
                    label: const Text(S.statement),
                  )),
            ),
          ],
        ),
        body: Obx(() {
          if (controller.loading.value) return const SkeletonList();
          if (controller.error.value.isNotEmpty && controller.items.isEmpty) {
            return ErrorState(message: controller.error.value, onRetry: controller.load);
          }
          final list = controller.items;
          return PaginatedList(
            header: _header(),
            itemCount: list.isEmpty ? 1 : list.length,
            hasMore: controller.hasMore.value,
            onLoadMore: () => controller.loadItems(more: true),
            onRefresh: controller.load,
            itemBuilder: (c, i) => list.isEmpty ? EmptyState(text: _emptyText(), icon: Icons.check_circle_outline) : _TxnCard(list[i]),
          );
        }),
      );

  String _emptyText() => switch (controller.tab.value) {
        'matched' => S.noMatched,
        'not_rd' => S.noNotRd,
        _ => S.noUnknown,
      };

  Widget _header() {
    final n = controller.counts;
    final total = n.values.fold(0, (a, b) => a + b);
    final rupees = controller.amounts.values.fold(0, (a, b) => a + (Fmt.toPaise(b) ?? 0));
    String amt(String tab) => Fmt.rupees(controller.amounts[tab] ?? '0');
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('${S.bankMeAaya} · $total · ${Fmt.rupees(Fmt.paiseToText(rupees))}',
                style: const TextStyle(color: AppColors.muted)),
            const SizedBox(height: 10),
            ClipRRect(
              borderRadius: BorderRadius.circular(6),
              child: SizedBox(
                height: 10,
                child: Row(children: [
                  for (final (k, color) in [('matched', Brand.primary), ('unknown', AppColors.cash), ('not_rd', AppColors.muted)])
                    if ((n[k] ?? 0) > 0) Expanded(flex: n[k]!, child: Container(color: color)),
                  if (total == 0) Expanded(child: Container(color: AppColors.progressTrack)),
                ]),
              ),
            ),
            const SizedBox(height: 10),
            Row(children: [
              _Count(S.juda, n['matched'] ?? 0, amt('matched'), Brand.primary),
              _Count(S.pehchaanBaaki, n['unknown'] ?? 0, amt('unknown'), AppColors.cash),
              _Count(S.rdNahi, n['not_rd'] ?? 0, amt('not_rd'), AppColors.muted),
            ]),
          ]),
        ),
      ),
      if (controller.days.isNotEmpty) ...[
        const SizedBox(height: 8),
        SizedBox(
          height: 40,
          child: ListView(scrollDirection: Axis.horizontal, children: [
            _DayChip(S.allDays, selected: controller.day.value == null, onTap: () => controller.setDay(null)),
            for (final d in controller.days)
              _DayChip(
                '${Fmt.shortDate(d['txn_date'].toString())}${d['din_band'] == true ? ' ✓' : ''}',
                selected: controller.day.value == d['txn_date'],
                onTap: () => controller.setDay(d['txn_date'].toString()),
              ),
          ]),
        ),
      ],
      const SizedBox(height: 8),
      SegmentedButton<String>(
        showSelectedIcon: false,
        segments: [
          ButtonSegment(value: 'unknown', label: Text(S.tabCount(S.tabBaaki, n['unknown'] ?? 0))),
          ButtonSegment(value: 'matched', label: Text(S.tabCount(S.juda, n['matched'] ?? 0))),
          ButtonSegment(value: 'not_rd', label: Text(S.tabCount(S.rdNahi, n['not_rd'] ?? 0))),
        ],
        selected: {controller.tab.value},
        onSelectionChanged: (s) => controller.setTab(s.first),
      ),
      if (controller.tab.value == 'unknown' && controller.items.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: AppDecor.tint(AppColors.amber),
            child: const Text(S.unknownHelp, style: TextStyle(color: AppColors.cashChipText)),
          ),
        ),
      for (final d in controller.days.where((d) => d['din_band'] == true).take(1))
        Padding(
          padding: const EdgeInsets.only(top: 10),
          child: Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(color: AppColors.successChip, borderRadius: BorderRadius.circular(14)),
            child: Row(children: [
              const Icon(Icons.check, color: AppColors.successText),
              const SizedBox(width: 8),
              Expanded(
                child: Text(S.dinBand(Fmt.shortDate(d['txn_date'].toString())),
                    style: const TextStyle(color: AppColors.successText, fontWeight: FontWeight.w600)),
              ),
            ]),
          ),
        ),
    ]);
  }

  // ---------------------------------------------------------------- upload

  Future<void> _upload(BuildContext context) async {
    if (!await controller.pickFile()) return;
    Object? r = await controller.upload();
    while (r == 'password') {
      if (!context.mounted) return;
      final pw = await _askPassword(context);
      if (pw == null) return;
      r = await controller.upload(password: pw.$1, savePassword: pw.$2);
    }
    if (r is Map && context.mounted) {
      final summary = r;
      final warnings = (summary['warnings'] as List?)?.cast<String>() ?? const [];
      await showAdaptiveDialog<void>(
        context: context,
        builder: (c) => AlertDialog.adaptive(
          title: const Text(S.uploadDone),
          content: Text([summary['message'].toString(), ...warnings].join('\n\n')),
          actions: [TextButton(onPressed: () => Navigator.pop(c), child: const Text(S.ok))],
        ),
      );
    }
  }

  Future<(String, bool)?> _askPassword(BuildContext context) {
    final c = TextEditingController();
    var save = true;
    return showAdaptiveDialog<(String, bool)>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setState) => AlertDialog.adaptive(
          title: const Text(S.passwordTitle),
          content: Material(
            color: Colors.transparent,
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text(S.passwordHelp),
              TextField(key: const ValueKey('statement-password'), controller: c, obscureText: true, autofocus: true),
              CheckboxListTile.adaptive(
                contentPadding: EdgeInsets.zero,
                value: save,
                onChanged: (v) => setState(() => save = v ?? false),
                title: const Text(S.savePassword),
              ),
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.pop(ctx), child: const Text(S.cancel)),
            TextButton(
              key: const ValueKey('password-ok'),
              onPressed: () => c.text.isEmpty ? null : Navigator.pop(ctx, (c.text, save)),
              child: const Text(S.ok),
            ),
          ],
        ),
      ),
    );
  }
}

class _Count extends StatelessWidget {
  const _Count(this.label, this.n, this.amount, this.color);

  final String label;
  final int n;
  final String amount; // ₹ jod
  final Color color;

  @override
  Widget build(BuildContext context) => Expanded(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(label, style: TextStyle(color: color, fontWeight: FontWeight.w600)),
          Text('$n', style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          Text(amount, style: const TextStyle(color: AppColors.muted, fontWeight: FontWeight.w600)),
        ]),
      );
}

class _DayChip extends StatelessWidget {
  const _DayChip(this.label, {required this.selected, required this.onTap});

  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(label: Text(label), selected: selected, onSelected: (_) => onTap()),
      );
}

/// Ek bank credit. Baaki: sujhav ("Haan, jodo") / Doosra / RD nahi. Juda / RD nahi: "Wapas lo".
class _TxnCard extends GetView<OnlineController> {
  const _TxnCard(this.t);

  final Map<String, dynamic> t;

  @override
  Widget build(BuildContext context) {
    final status = t['status'] as String;
    final utr = t['utr'].toString();
    final suggested = t['suggested_customer_id'] as int?; // paisa customer me judta hai (saare khaton me)
    final unknown = status == 'unknown';
    return Card(
      shape: unknown && suggested != null
          ? RoundedRectangleBorder(borderRadius: BorderRadius.circular(18), side: const BorderSide(color: AppColors.cash))
          : null,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text((t['payer_name'] ?? S.noName).toString(),
                  style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700), maxLines: 2, overflow: TextOverflow.ellipsis),
            ),
            Text(Fmt.rupees(t['amount'].toString()), style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ]),
          const SizedBox(height: 2),
          Text([
            Fmt.shortDate(t['txn_date'].toString()),
            if (t['payer_bank'] != null) t['payer_bank'],
            S.utr(utr.length > 4 ? utr.substring(utr.length - 4) : utr),
          ].join(' · '), style: const TextStyle(color: AppColors.muted)),
          if (t['payer_vpa_masked'] != null) _line(S.payerUpi, t['payer_vpa_masked'].toString()),
          if (_usefulNote(t['note'])) _line(S.payerNote, t['note'].toString()),
          if (t['possible_duplicate'] == true || (t['match_note'] ?? '').toString().isNotEmpty) ...[
            const SizedBox(height: 6),
            Wrap(spacing: 6, runSpacing: 6, children: [
              if (t['possible_duplicate'] == true) const StatusChip.danger(S.checkKarein),
              if ((t['match_note'] ?? '').toString().isNotEmpty) StatusChip(t['match_note'].toString()),
            ]),
          ],
          if (!unknown && t['customer_name'] != null) ...[
            const SizedBox(height: 6),
            Text('${t['customer_name']} · ${t['account_code'] ?? ''}', style: const TextStyle(fontWeight: FontWeight.w600)),
          ],
          if (unknown && suggested != null) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(10),
              decoration: BoxDecoration(color: AppColors.cashChip, borderRadius: BorderRadius.circular(14)),
              child: Row(children: [
                Avatar(initials: _initials(t['customer_name']?.toString() ?? '?')),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    const Text(S.shayadYe, style: TextStyle(color: AppColors.cashChipText)),
                    Text('${t['customer_name'] ?? ''} · ${t['account_code'] ?? ''}',
                        style: const TextStyle(fontWeight: FontWeight.w700)),
                  ]),
                ),
              ]),
            ),
          ],
          const SizedBox(height: 10),
          Obx(() {
            final busy = controller.busy.value;
            if (!unknown) {
              return Align(
                alignment: Alignment.centerRight,
                child: TextButton(onPressed: busy ? null : () => _undo(context), child: const Text(S.wapasLo)),
              );
            }
            return Row(children: [
              if (suggested != null) ...[
                Expanded(
                  flex: 2,
                  child: FilledButton(
                    key: ValueKey('jodo-${t['id']}'),
                    onPressed: busy ? null : () => _link(context, suggested),
                    child: const Text(S.haanJodo),
                  ),
                ),
                const SizedBox(width: 8),
              ],
              Expanded(
                child: OutlinedButton(
                  key: ValueKey('pick-${t['id']}'),
                  onPressed: busy ? null : () => _pickAndLink(context),
                  child: Text(suggested != null ? S.doosra : S.chuno),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: OutlinedButton(
                  key: ValueKey('notrd-${t['id']}'),
                  onPressed: busy ? null : () => controller.notRd(t),
                  child: const Text(S.rdNahi),
                ),
              ),
            ]);
          }),
          if (unknown && suggested != null)
            const Padding(
              padding: EdgeInsets.only(top: 8),
              child: Text(S.jodneKeBaad, style: TextStyle(color: AppColors.muted, fontSize: 13)),
            ),
        ]),
      ),
    );
  }

  static Widget _line(String label, String value) => Padding(
        padding: const EdgeInsets.only(top: 2),
        child: Text('$label: $value', style: const TextStyle(color: AppColors.muted, fontSize: 13)),
      );

  /// Bank ka apna note ("PAYMENTFROMPHONE", "UPI") kaam ka nahi; customer ka likha note dikhao.
  static bool _usefulNote(Object? note) {
    final n = (note ?? '').toString().replaceAll(' ', '').toUpperCase();
    return n.isNotEmpty && !n.startsWith('PAYMENTFROM') && n != 'UPI' && n != 'PAYMENT';
  }

  static String _initials(String name) {
    final p = name.trim().split(RegExp(r'\s+')).where((e) => e.isNotEmpty).toList();
    if (p.isEmpty) return '?';
    return (p.first[0] + (p.length > 1 ? p.last[0] : '')).toUpperCase();
  }

  Future<void> _link(BuildContext context, int customerId) async {
    if (await controller.link(t, customerId) == 'reason' && context.mounted) {
      final reason = await askText(context, S.linkReason, minLength: 3);
      if (reason != null) await controller.link(t, customerId, reason: reason);
    }
  }

  Future<void> _pickAndLink(BuildContext context) async {
    final picked = await pickCustomer(context, controller.searchCustomers, initial: '');
    if (picked != null && context.mounted) await _link(context, picked.id);
  }

  Future<void> _undo(BuildContext context) async {
    final reason = await askText(context, S.wapasReason, minLength: 3);
    if (reason == null || !context.mounted) return;
    final forget = t['status'] == 'matched' && await confirmDialog(context, S.forgetPayer, yes: S.ok);
    await controller.undo(t, reason, forgetPayer: forget);
  }
}
