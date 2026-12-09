import '../core/formatters.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../models/rd_account.dart';
import 'states.dart';

/// Ek hi account => wahi. Kai => chuno. Koi nahi => null (toast).
Future<RdAccount?> pickAccount(BuildContext context, List<RdAccount> list) async {
  if (list.isEmpty) {
    toast(S.noAccounts);
    return null;
  }
  if (list.length == 1) return list.first;
  return showModalBottomSheet<RdAccount>(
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
            title: Text('${a.qrCode} · ${S.roz(Fmt.rupees(a.daily))}'),
            trailing: a.baakiPaise > 0
                ? Text(S.baaki(Fmt.rupees(a.baaki)), style: const TextStyle(color: AppColors.dangerText))
                : const StatusChip.success(S.paid),
            onTap: () => Navigator.pop(c, a),
          ),
      ]),
    ),
  );
}

/// List ki har row par chhota "+ Entry" button (seedha cash entry).
class EntryButton extends StatelessWidget {
  const EntryButton({super.key, required this.onPressed});

  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => FilledButton.tonalIcon(
        style: FilledButton.styleFrom(
          minimumSize: const Size(0, 40),
          padding: const EdgeInsets.symmetric(horizontal: 12),
          visualDensity: VisualDensity.compact,
        ),
        onPressed: onPressed,
        icon: const Icon(Icons.add, size: 18),
        label: const Text(S.addEntry),
      );
}
