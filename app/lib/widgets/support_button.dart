import 'package:url_launcher/url_launcher.dart';

import '../core/brand.dart';
import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import 'icon_bubble.dart';
import 'states.dart';

/// "Madad chahiye?" button: tap => Call / WhatsApp support (number brand.dart se).
class SupportButton extends StatelessWidget {
  const SupportButton({super.key});

  static String get _shown =>
      '${Brand.supportPhone.substring(0, 5)} ${Brand.supportPhone.substring(5)}'; // 95540 66588

  Future<void> _open(String link) async {
    if (!await launchUrl(Uri.parse(link), mode: LaunchMode.externalApplication)) toast(S.cantOpen);
  }

  @override
  Widget build(BuildContext context) => TextButton.icon(
        key: const ValueKey('support'),
        onPressed: () => showModalBottomSheet<void>(
          context: context,
          showDragHandle: true,
          builder: (c) => SafeArea(
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const Text(S.madad, style: TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
              Text(_shown, style: const TextStyle(color: AppColors.muted)),
              const SizedBox(height: 8),
              ListTile(
                leading: const IconBubble(Icons.call_outlined, AppColors.sky, size: 40),
                title: const Text(S.callKaro),
                onTap: () {
                  Navigator.pop(c);
                  _open('tel:+91${Brand.supportPhone}');
                },
              ),
              ListTile(
                leading: const IconBubble(Icons.chat_outlined, AppColors.whatsapp, size: 40),
                title: const Text(S.whatsappKaro),
                onTap: () {
                  Navigator.pop(c);
                  _open('https://wa.me/91${Brand.supportWhatsApp}');
                },
              ),
              const SizedBox(height: 8),
            ]),
          ),
        ),
        icon: const Icon(Icons.support_agent),
        label: const Text(S.madadChahiye),
      );
}
