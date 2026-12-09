import '../core/formatters.dart';
import '../core/strings.dart';
import '../core/ui.dart';
import '../models/payment.dart';

/// "Entry badlo" form. Admin (full=true): amount, kab mila, Cash/Online. Collector: sirf amount.
/// Wajah zaroori. Lautata hai server ko bhejne wali body (sirf badli hui cheezein) ya null (band kiya).
Future<Map<String, dynamic>?> editEntrySheet(BuildContext context, Payment p, {required bool full}) {
  final amount = TextEditingController(text: p.amount);
  final reason = TextEditingController();
  var received = DateTime.tryParse(p.receivedOn) ?? Fmt.todayIndia();
  var mode = p.mode;
  return showModalBottomSheet<Map<String, dynamic>>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) {
        final paise = Fmt.toPaise(amount.text);
        final ok = paise != null && paise > 0 && reason.text.trim().length >= 3;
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
              const SizedBox(height: 12),
              TextField(
                key: const ValueKey('edit-reason'),
                controller: reason,
                decoration: const InputDecoration(labelText: S.editReason),
                onChanged: (_) => setState(() {}),
              ),
              const SizedBox(height: 16),
              FilledButton(
                key: const ValueKey('edit-save'),
                onPressed: !ok
                    ? null
                    : () => Navigator.pop(ctx, {
                          'amount': Fmt.paiseToText(paise),
                          if (full && Fmt.apiDate(received) != p.receivedOn) 'received_on': Fmt.apiDate(received),
                          if (full && mode != p.mode) 'mode': mode,
                          'reason': reason.text.trim(),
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
