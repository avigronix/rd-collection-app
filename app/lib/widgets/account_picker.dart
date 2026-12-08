import 'dart:async';

import '../core/formatters.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../models/account_choice.dart';
import 'search_field.dart';

/// Neeche se sheet: naam / mobile / QR code likho => account chuno. search = controller ka phone-DB search.
Future<AccountChoice?> pickAccount(BuildContext context, Future<List<AccountChoice>> Function(String) search,
    {String initial = ''}) =>
    showModalBottomSheet<AccountChoice>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => _PickerSheet(search: search, initial: initial),
    );

class _PickerSheet extends StatefulWidget {
  const _PickerSheet({required this.search, required this.initial});

  final Future<List<AccountChoice>> Function(String) search;
  final String initial;

  @override
  State<_PickerSheet> createState() => _PickerSheetState();
}

class _PickerSheetState extends State<_PickerSheet> {
  late final text = TextEditingController(text: widget.initial);
  List<AccountChoice> results = [];
  Timer? _wait;

  @override
  void initState() {
    super.initState();
    _run(widget.initial);
  }

  Future<void> _run(String q) async {
    final r = await widget.search(q);
    if (mounted) setState(() => results = r);
  }

  @override
  void dispose() {
    _wait?.cancel();
    text.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(context).viewInsets.bottom),
        child: SizedBox(
          height: MediaQuery.of(context).size.height * 0.7,
          child: Column(children: [
            const Text(S.pickAccountTitle, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700)),
            Padding(
              padding: const EdgeInsets.all(16),
              child: SearchField(
                controller: text,
                hint: S.searchAccount,
                onChanged: (v) {
                  _wait?.cancel();
                  _wait = Timer(const Duration(milliseconds: 300), () => _run(v));
                },
              ),
            ),
            Expanded(
              child: ListView.builder(
                itemCount: results.length,
                itemBuilder: (c, i) {
                  final r = results[i];
                  return ListTile(
                    title: Text(r.customer.name),
                    subtitle: Text('${r.account.qrCode} · ${S.roz(Fmt.rupees(r.account.daily))} · ${r.customer.mobileText}'),
                    trailing: r.account.isBand ? const Text(S.band, style: TextStyle(color: AppColors.dangerText)) : null,
                    onTap: () => Navigator.pop(context, r),
                  );
                },
              ),
            ),
          ]),
        ),
      );
}
