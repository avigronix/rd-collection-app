import 'package:get/get.dart';

import 'core/brand.dart';
import 'core/routes.dart';
import 'core/theme.dart';
import 'core/ui.dart';
import 'services/api_client.dart';
import 'services/api_service.dart';
import 'services/auth_service.dart';
import 'services/background_sync.dart';
import 'services/local_db.dart';
import 'services/sync_service.dart';

/// App shuru: sirf LocalDb + session padho (tez), phir sahi screen (login / PIN / home).
Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final db = LocalDb();
  await db.open();
  final api = Get.put(ApiService(ApiClient()), permanent: true);
  Get.put(db, permanent: true);
  final auth = await Get.put(AuthService(api, db), permanent: true).init();
  await Get.put(SyncService(api, db), permanent: true).init();
  await BackgroundSync.init();
  runApp(RdApp(initialRoute: await auth.nextRoute()));
}

class RdApp extends StatelessWidget {
  const RdApp({super.key, required this.initialRoute});

  final String initialRoute;

  @override
  Widget build(BuildContext context) => GetMaterialApp(
        title: Brand.appName,
        debugShowCheckedModeBanner: false,
        theme: buildTheme(),
        initialRoute: initialRoute,
        getPages: Routes.pages,
        defaultTransition: Transition.native,
      );
}
