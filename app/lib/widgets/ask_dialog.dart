import '../core/strings.dart';
import '../core/ui.dart';

/// Ek khaana bhar ke "Theek hai": amount / wajah / note. Nahi dabaya => null.
/// money=true => number keyboard. minLength => itna likhe bina "Theek hai" band.
Future<String?> askText(BuildContext context, String title,
    {String? hint, String initial = '', bool money = false, int minLength = 1, String? help, int maxLines = 1, bool secret = false, bool phone = false}) {
  final c = TextEditingController(text: initial);
  return showAdaptiveDialog<String>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setState) => AlertDialog.adaptive(
        title: Text(title),
        content: Material(
          color: Colors.transparent,
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            if (help != null) Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(help)),
            TextField(
              key: const ValueKey('ask-field'),
              controller: c,
              autofocus: true,
              maxLines: secret ? 1 : maxLines,
              obscureText: secret,
              keyboardType: money
                  ? const TextInputType.numberWithOptions(decimal: true)
                  : phone
                      ? TextInputType.phone
                      : TextInputType.text,
              decoration: InputDecoration(hintText: hint, prefixText: money ? '₹ ' : null),
              onChanged: (_) => setState(() {}),
            ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx), child: const Text(S.cancel)),
          TextButton(
            key: const ValueKey('ask-ok'),
            onPressed: c.text.trim().length < minLength ? null : () => Navigator.pop(ctx, c.text.trim()),
            child: const Text(S.ok),
          ),
        ],
      ),
    ),
  );
}
