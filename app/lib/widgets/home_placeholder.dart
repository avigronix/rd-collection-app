import 'package:get/get.dart';

import '../core/strings.dart';
import '../core/theme.dart';
import '../core/ui.dart';
import '../services/api_client.dart';
import '../services/auth_service.dart';
import 'brand_logo.dart';
import 'sync_badge.dart';

/// A1: login ke baad role ka home (asli screens agle milestones me). Logout yahin se.
class HomePlaceholder extends StatelessWidget {
  const HomePlaceholder({super.key, required this.roleLabel, this.showSync = false});

  final String roleLabel;
  final bool showSync; // admin / vasuli wala: upar SyncBadge

  @override
  Widget build(BuildContext context) {
    final user = Get.find<AuthService>().user.value;
    return Scaffold(
      appBar: AppBar(title: Text(roleLabel), actions: [
        if (showSync) const SyncBadge(),
        const LogoutButton(),
      ]),
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              const BrandLogo(size: 80),
              const SizedBox(height: 20),
              Text(S.hello(user?.name ?? ''), style: Theme.of(context).textTheme.headlineSmall),
              const SizedBox(height: 8),
              Text(S.comingSoon, style: const TextStyle(color: AppColors.muted), textAlign: TextAlign.center),
            ]),
          ),
        ),
      ),
    );
  }
}

/// AppBar ka logout button (puchh ke). Sync baaki ho to logout nahi hota (entry na khoye).
class LogoutButton extends StatelessWidget {
  const LogoutButton({super.key});

  Future<void> _logout() async {
    final yes = await Get.dialog<bool>(AlertDialog.adaptive(
      content: const Text(S.logoutConfirm),
      actions: [
        TextButton(onPressed: () => Get.back(result: false), child: const Text(S.cancel)),
        TextButton(onPressed: () => Get.back(result: true), child: const Text(S.logout)),
      ],
    ));
    if (yes != true) return;
    try {
      await Get.find<AuthService>().logout();
    } on AppError catch (e) {
      Get.snackbar(S.logout, e.message);
    }
  }

  @override
  Widget build(BuildContext context) =>
      IconButton(onPressed: _logout, icon: const Icon(Icons.logout), tooltip: S.logout);
}
