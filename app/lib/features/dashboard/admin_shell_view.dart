import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../widgets/app_scaffold.dart';
import '../customers/customers_controller.dart';
import '../customers/customers_view.dart';
import '../messages/messages_controller.dart';
import '../messages/messages_view.dart';
import '../online/online_controller.dart';
import '../reports/reports_controller.dart';
import '../reports/reports_view.dart';
import '../online/online_view.dart';
import 'dashboard_controller.dart';
import 'dashboard_view.dart';

/// Admin ka ghar: neeche 5 tab (Home, Customer, Online, Message, Report). Khulte hi chupchaap sync.
class AdminShellView extends StatelessWidget {
  const AdminShellView({super.key});

  @override
  Widget build(BuildContext context) => AppScaffold(autoSync: true, tabs: [
        ShellTab(S.tabHome, Icons.home_outlined, () {
          Get.put(DashboardController());
          return const DashboardView();
        }),
        ShellTab(S.tabCustomer, Icons.people_outline, () {
          Get.put(CustomersController());
          return const CustomersView();
        }),
        ShellTab(S.tabOnline, Icons.download_outlined, () {
          Get.put(OnlineController());
          return const OnlineView();
        }),
        ShellTab(S.tabMessage, Icons.chat_bubble_outline, () {
          Get.put(MessagesController());
          return const MessagesView();
        }),
        ShellTab(S.tabReport, Icons.bar_chart_outlined, () {
          Get.put(ReportsController());
          return const ReportsView();
        }),
      ]);
}
