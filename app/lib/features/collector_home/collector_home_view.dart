import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../widgets/app_scaffold.dart';
import '../customers/customers_controller.dart';
import '../customers/customers_view.dart';
import '../hisaab/hisaab_controller.dart';
import '../hisaab/hisaab_view.dart';
import '../today/today_controller.dart';
import '../today/today_view.dart';

/// Vasuli wale ka ghar: neeche 3 tab (Aaj, Customer, Hisaab). Khulte hi chupchaap sync.
class CollectorHomeView extends StatelessWidget {
  const CollectorHomeView({super.key});

  @override
  Widget build(BuildContext context) => AppScaffold(autoSync: true, tabs: [
        ShellTab(S.tabAaj, Icons.today_outlined, () {
          Get.put(TodayController());
          return const TodayView();
        }),
        ShellTab(S.tabCustomer, Icons.people_outline, () {
          Get.put(CustomersController());
          return const CustomersView();
        }),
        ShellTab(S.tabHisaab, Icons.account_balance_wallet_outlined, () {
          Get.put(HisaabController());
          return const HisaabView();
        }),
      ]);
}
