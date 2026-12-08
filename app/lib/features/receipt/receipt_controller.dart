import 'package:get/get.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/strings.dart';
import '../../widgets/states.dart';

/// Raseed screen: entry ki jaankari (Get.arguments) + WhatsApp/SMS dobara kholna.
class ReceiptController extends GetxController {
  final Map<String, dynamic> data = Map<String, dynamic>.from((Get.arguments as Map?) ?? const {});

  bool get hasData => data.isNotEmpty;
  bool get synced => data['synced'] == true;
  String? get link => data['link'] as String?;

  Future<void> openMessage() async {
    final l = link;
    if (l == null) return;
    try {
      if (!await launchUrl(Uri.parse(l), mode: LaunchMode.externalApplication)) toast(S.cantOpen);
    } catch (_) {
      toast(S.cantOpen);
    }
  }

  void done() => Get.back();
}
