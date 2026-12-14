import '../core/formatters.dart';
import '../core/strings.dart';
import '../core/ui.dart';
import '../models/payment.dart';

/// "Entry badlo" form. Admin (full=true): amount, kab mila, Cash/Online. Collector: sirf amount.
/// Parivaar (holders hain): "Paisa kisne diya" bhi badal sakte hain (head = khaali).
/// Wajah dropdown se zaroori ("Anya" => khud likhein). Lautata hai server ko bhejne wali body
/// (sirf badli hui cheezein) ya null (band kiya).
Future<Map<String, dynamic>?> editEntrySheet(BuildContext context, Payment p,
    {required bool full, String head = '', List<String> holders = const []}) {
  final amount = TextEditingController(text: p.amount);
  final reason = TextEditingController();
  var received = DateTime.tryParse(p.receivedOn) ?? Fmt.todayIndia();
  var mode = p.mode;
  String? paidBy = p.paidByName; // null = customer (head) khud
  final names = [...holders, if (paidBy != null && !holders.contains(paidBy)) paidBy];
  String? picked; // dropdown ki wajah
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final paise = Fmt.toPaise(amount.text);
        final other = picked == S.editReasonOther;
        final why = other ? reason.text.trim() : (picked ?? '');
        final ok = paise != null && paise > 0 && why.length >= 3;
        return Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 16 + MediaQuery.of(ctx).viewInsets.bottom),
          child: SingleChildScrollView(
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Text(S.editEntry, style: Theme.of(ctx).textTheme.titleLarge),
              if (!full) Padding(padding: const EdgeInsets.only(top: 4), child: Text(S.collectorEditHelp)),
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('edit-amount'),
                controller: amount,
                keyboardType: const TextInputType.numberWithOptions(decimal: true),
                decoration: const InputDecoration(labelText: S.newAmount, prefixText: '₹ '),
                onChanged: (_) => setState(() {}),
              ),
              if (full) ...[
                const SizedBox(height: 12),
                ListTile(
                  key: const ValueKey('edit-date'),
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.event_outlined),
                  title: const Text(S.receivedOn),
                  subtitle: Text(Fmt.date(Fmt.apiDate(received))),
                  trailing: const Icon(Icons.edit_calendar_outlined),
                  onTap: () async {
                    final today = Fmt.todayIndia();
                    final d = await showDatePicker(
                      context: ctx,
                      initialDate: received.isAfter(today) ? today : received,
                      firstDate: DateTime(today.year - 6),
                      lastDate: today,
                      helpText: S.receivedOn,
                    );
                    if (d != null) setState(() => received = d);
                  },
                ),
                SegmentedButton<String>(
                  key: const ValueKey('edit-mode'),
                  segments: const [
                    ButtonSegment(value: 'cash', label: Text(S.cash), icon: Icon(Icons.payments_outlined)),
                    ButtonSegment(value: 'online', label: Text(S.online), icon: Icon(Icons.qr_code_2)),
                  ],
                  selected: {mode},
                  onSelectionChanged: (s) => setState(() => mode = s.first),
                ),
              ],
              if (names.isNotEmpty) ...[
                const SizedBox(height: 12),
                Text(S.paidByLabel, style: Theme.of(ctx).textTheme.labelLarge),
                const SizedBox(height: 6),
                Wrap(spacing: 8, runSpacing: 8, children: [
                  ChoiceChip(
                    key: const ValueKey('edit-paid-by-head'),
                    label: Text(head),
                    selected: paidBy == null,
                    onSelected: (_) => setState(() => paidBy = null),
                  ),
                  for (final n in names)
                    ChoiceChip(
                      key: ValueKey('edit-paid-by-$n'),
                      label: Text(n),
                      selected: paidBy == n,
                      onSelected: (_) => setState(() => paidBy = n),
                    ),
                ]),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<String>(
                key: const ValueKey('edit-reason-pick'),
                initialValue: picked,
                isExpanded: true,
                decoration: const InputDecoration(labelText: S.editReason),
                items: [for (final r in S.editReasons) DropdownMenuItem(value: r, child: Text(r))],
                onChanged: (v) => setState(() => picked = v),
              ),
              if (other) ...[
                const SizedBox(height: 10),
                TextField(
                  key: const ValueKey('edit-reason'),
                  controller: reason,
                  autofocus: true,
                  decoration: const InputDecoration(labelText: S.editReasonWrite),
                  onChanged: (_) => setState(() {}),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('edit-save'),
                onPressed: !ok
                    ? null
                    : () => Navigator.pop(ctx, {
                          'amount': Fmt.paiseToText(paise),
                          if (full && Fmt.apiDate(received) != p.receivedOn) 'received_on': Fmt.apiDate(received),
                          if (full && mode != p.mode) 'mode': mode,
                          if (paidBy != p.paidByName) 'paid_by_name': paidBy,
                          'reason': why,
                        }),
                child: const Text(S.save),
              ),
            ]),
          ),
        );
      },
    ),
  );
}

/// Entry ki poori history (server /payments/{id}/history): kab, kisne, kya badla, kyun.
Future<void> entryHistorySheet(BuildContext context, List<Map<String, dynamic>> rows) => showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (ctx) => SafeArea(
        child: ConstrainedBox(
          constraints: BoxConstraints(maxHeight: MediaQuery.of(ctx).size.height * 0.7),
          child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(16, 0, 16, 16), children: [
            Text(S.entryHistory, style: Theme.of(ctx).textTheme.titleLarge),
            if (rows.isEmpty) const Padding(padding: EdgeInsets.all(16), child: Text(S.historyEmpty)),
            for (final r in rows)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: Icon(switch (r['action']) {
                  'create' => Icons.add_circle_outline,
                  'delete' => Icons.delete_outline,
                  _ => Icons.edit_outlined,
                }),
                title: Text('${switch (r['action']) {
                  'create' => S.historyCreate,
                  'delete' => S.historyDelete,
                  _ => S.historyUpdate,
                }} · ${Fmt.dateTime(r['at'])} · ${r['user_name'] ?? ''}'),
                subtitle: Text([
                  ..._changes(r),
                  if ((r['reason'] as String? ?? '').isNotEmpty) '${S.editReason}: ${r['reason']}',
                ].join('\n')),
              ),
          ]),
        ),
      ),
    );

/// "Amount: ₹500 → ₹600" jaisi lines (sirf jo badla).
List<String> _changes(Map<String, dynamic> r) {
  final old = Map<String, dynamic>.from(r['old_values'] as Map? ?? const {});
  final now = Map<String, dynamic>.from(r['new_values'] as Map? ?? const {});
  String show(String k, Object? v) => v == null
      ? '—'
      : k == 'amount'
          ? Fmt.rupees(v)
          : k == 'received_on'
              ? Fmt.date(v)
              : '$v';
  return [
    for (final k in now.keys)
      if (S.fieldNames.containsKey(k) && '${old[k]}' != '${now[k]}' && r['action'] == 'update')
        S.historyChange(S.fieldNames[k]!, show(k, old[k]), show(k, now[k])),
  ];
}
