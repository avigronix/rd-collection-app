import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';
import 'package:workmanager/workmanager.dart';

import 'api_client.dart';
import 'api_service.dart';
import 'auth_service.dart';
import 'local_db.dart';
import 'sync_service.dart';

/// App band ho tab bhi har ~15 min sync (Android workmanager; iPhone par jab iOS chahe — bharosa mat karo).
/// Asli raasta foreground triggers hi hain (SyncService.startAuto). Web par ye sab kuch nahi karta.
class BackgroundSync {
  /// iOS: yahi naam ios/Runner/AppDelegate.swift aur Info.plist (BGTaskSchedulerPermittedIdentifiers) me hai.
  static const task = 'com.avigronix.rdCollection.sync';

  static bool get _supported => !kIsWeb && (defaultTargetPlatform == TargetPlatform.android ||
      defaultTargetPlatform == TargetPlatform.iOS);

  /// main() me ek baar.
  static Future<void> init() async {
    if (!_supported) return;
    try {
      await Workmanager().initialize(callbackDispatcher);
    } catch (e) {
      debugPrint('background sync init: $e');
    }
  }

  /// Admin / vasuli wale ka login hone par (dobara bulana safe — "keep").
  static Future<void> start() async {
    if (!_supported) return;
    try {
      await Workmanager().registerPeriodicTask(task, task,
          frequency: const Duration(minutes: 15),
          constraints: Constraints(networkType: NetworkType.connected),
          existingWorkPolicy: ExistingPeriodicWorkPolicy.keep);
    } catch (e) {
      debugPrint('background sync start: $e');
    }
  }

  /// Logout par.
  static Future<void> stop() async {
    if (!_supported) return;
    try {
      await Workmanager().cancelAll();
    } catch (e) {
      debugPrint('background sync stop: $e');
    }
  }
}

/// OS ise alag se chalata hai (app ki screens nahi hoti): apna LocalDb + ApiService bana ke push + pull.
@pragma('vm:entry-point')
void callbackDispatcher() {
  Workmanager().executeTask((task, input) async {
    WidgetsFlutterBinding.ensureInitialized();
    try {
      final db = LocalDb();
      await db.open();
      final api = ApiService(ApiClient());
      final auth = await AuthService(api, db).init();
      final user = auth.user.value;
      if (user == null || user.isCustomer) return true; // customer ka offline data nahi
      await SyncService(api, db).syncNow();
    } catch (e) {
      debugPrint('background sync: $e'); // agli baar phir; entry outbox me surakshit
    }
    return true;
  });
}
