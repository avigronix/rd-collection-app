import 'package:get/get.dart';

import '../services/auth_service.dart';

import '../features/reports/report_list_controller.dart';
import '../features/reports/report_list_view.dart';
import '../features/alerts/alerts_controller.dart';
import '../features/alerts/alerts_view.dart';
import '../features/users/users_controller.dart';
import '../features/users/users_view.dart';
import '../features/settings/settings_controller.dart';
import '../features/settings/settings_view.dart';
import '../features/complaints/complaints_controller.dart';
import '../features/complaints/complaints_view.dart';
import '../features/account/account_controller.dart';
import '../features/account/account_form_controller.dart';
import '../features/account/account_form_view.dart';
import '../features/account/account_view.dart';
import '../features/collector_home/collector_home_view.dart';
import '../features/customer_detail/customer_detail_controller.dart';
import '../features/customer_detail/customer_detail_view.dart';
import '../features/customer_form/customer_form_controller.dart';
import '../features/customer_form/customer_form_view.dart';
import '../features/customer_home/customer_home_controller.dart';
import '../features/customer_home/customer_home_view.dart';
import '../features/dashboard/admin_shell_view.dart';
import '../features/entry/entry_controller.dart';
import '../features/entry/entry_view.dart';
import '../features/handover/handover_controller.dart';
import '../features/handover/handover_view.dart';
import '../features/login/change_password_controller.dart';
import '../features/login/change_password_view.dart';
import '../features/login/login_controller.dart';
import '../features/login/login_view.dart';
import '../features/pin/pin_controller.dart';
import '../features/pin/pin_view.dart';
import '../features/post_office/post_office_controller.dart';
import '../features/post_office/post_office_view.dart';
import '../features/po_split/po_split_controller.dart';
import '../features/po_split/po_split_view.dart';
import '../features/qr_card/qr_card_controller.dart';
import '../features/qr_card/qr_card_view.dart';
import '../features/receipt/receipt_controller.dart';
import '../features/receipt/receipt_view.dart';
import 'ui.dart';

/// Saari screens ke naam + kaunsa controller. iOS par back-swipe (Transition.native).
class Routes {
  Routes._();

  static const login = '/login';
  static const changePassword = '/change-password';
  static const pin = '/pin';
  static const adminHome = '/admin';
  static const collectorHome = '/collector';
  static const customerHome = '/customer';

  // admin (A2) — :id URL me hai, taaki Chrome reload par bhi wahi screen khule
  static const customerDetail = '/customers/:id';
  static String customer(int id) => '/customers/$id';
  static const customerForm = '/customer-form'; // ?id= => badlo
  static String customerFormFor(int id) => '$customerForm?id=$id';
  static const accountDetail = '/accounts/:id';
  static String account(int id) => '/accounts/$id';
  static const accountForm = '/account-form'; // ?customer_id= (naya) ya ?id= (badlo)
  static String accountFormNew(int customerId) => '$accountForm?customer_id=$customerId';
  static String accountFormEdit(int id) => '$accountForm?id=$id';
  static const qrCard = '/qr/:id';
  static String qr(int customerId) => '/qr/$customerId'; // customer ka QR

  static const entry = '/entry'; // ?customer_id=
  static String entryFor(int customerId) => '$entry?customer_id=$customerId';
  static const receipt = '/receipt';

  static const handovers = '/handovers'; // admin
  static const postOffice = '/post-office';
  static const poSplit = '/post-office/split'; // ₹20,000 group
  static const reportList = '/report-list'; // ?kind=baaki|monthly|growth|khata|audit
  static String report(String kind) => '$reportList?kind=$kind';
  static const alerts = '/alerts';
  static const users = '/users';
  static const settings = '/settings';
  static const complaints = '/complaints';

  static const _staff = ['admin', 'collector'];
  static const _admin = ['admin'];
  static const _all = ['admin', 'collector', 'customer']; // customer: sirf apna (server check karta hai)

  static final pages = [
    GetPage(name: login, page: () => const LoginView(), binding: BindingsBuilder.put(LoginController.new)),
    GetPage(
      name: changePassword,
      page: () => const ChangePasswordView(),
      binding: BindingsBuilder.put(ChangePasswordController.new),
    ),
    GetPage(name: pin, page: () => const PinView(), binding: BindingsBuilder.put(PinController.new)),
    GetPage(name: adminHome, page: () => const AdminShellView(), middlewares: [AuthGuard(_admin)]),
    GetPage(
      name: collectorHome,
      page: () => const CollectorHomeView(),
      middlewares: [
        AuthGuard(['collector']),
      ],
    ),
    GetPage(
      name: customerHome,
      page: () => const CustomerHomeView(),
      binding: BindingsBuilder.put(CustomerHomeController.new),
      middlewares: [
        AuthGuard(['customer']),
      ],
    ),
    GetPage(
      name: customerDetail,
      page: () => const CustomerDetailView(),
      binding: BindingsBuilder.put(CustomerDetailController.new),
      middlewares: [AuthGuard(_staff)],
    ),
    GetPage(
      name: customerForm,
      page: () => const CustomerFormView(),
      binding: BindingsBuilder.put(CustomerFormController.new),
      middlewares: [AuthGuard(_admin)],
    ),
    GetPage(
      name: accountDetail,
      page: () => const AccountView(),
      binding: BindingsBuilder.put(AccountController.new),
      middlewares: [AuthGuard(_all)],
    ),
    GetPage(
      name: accountForm,
      page: () => const AccountFormView(),
      binding: BindingsBuilder.put(AccountFormController.new),
      middlewares: [AuthGuard(_admin)],
    ),
    GetPage(
      name: entry,
      page: () => const EntryView(),
      binding: BindingsBuilder.put(EntryController.new),
      middlewares: [AuthGuard(_staff)],
    ),
    GetPage(
      name: receipt,
      page: () => const ReceiptView(),
      binding: BindingsBuilder.put(ReceiptController.new),
      middlewares: [AuthGuard(_staff)],
    ),
    GetPage(
      name: qrCard,
      page: () => const QrCardView(),
      binding: BindingsBuilder.put(QrCardController.new),
      middlewares: [AuthGuard(_all)],
    ),
    GetPage(
      name: handovers,
      page: () => const HandoverView(),
      binding: BindingsBuilder.put(HandoverController.new),
      middlewares: [AuthGuard(_admin)],
    ),
    GetPage(
      name: poSplit,
      page: () => const PoSplitView(),
      binding: BindingsBuilder.put(PoSplitController.new),
      middlewares: [AuthGuard(_admin)],
    ),
    GetPage(
      name: postOffice,
      page: () => const PostOfficeView(),
      binding: BindingsBuilder.put(PostOfficeController.new),
      middlewares: [AuthGuard(_admin)],
    ),
    GetPage(
      name: reportList,
      page: () => const ReportListView(),
      binding: BindingsBuilder.put(ReportListController.new),
      middlewares: [AuthGuard(_admin)],
    ),
    GetPage(
      name: alerts,
      page: () => const AlertsView(),
      binding: BindingsBuilder.put(AlertsController.new),
      middlewares: [AuthGuard(_admin)],
    ),
    GetPage(
      name: users,
      page: () => const UsersView(),
      binding: BindingsBuilder.put(UsersController.new),
      middlewares: [AuthGuard(_admin)],
    ),
    GetPage(
      name: settings,
      page: () => const SettingsView(),
      binding: BindingsBuilder.put(SettingsController.new),
      middlewares: [AuthGuard(_admin)],
    ),
    GetPage(
      name: complaints,
      page: () => const ComplaintsView(),
      binding: BindingsBuilder.put(ComplaintsController.new),
      middlewares: [AuthGuard(_admin)],
    ),
  ];
}

/// Andar ki har screen ka pehredaar: login + PIN ke bina, ya doosre role ki screen, nahi khulegi.
/// (Chrome me reload par URL se seedha screen khul sakti thi — ye use bhi rokta hai.)
class AuthGuard extends GetMiddleware {
  AuthGuard(this.roles);

  final List<String> roles; // kaun khol sakta hai

  @override
  RouteSettings? redirect(String? route) {
    final auth = Get.find<AuthService>();
    final u = auth.user.value;
    if (u == null) return const RouteSettings(name: Routes.login);
    if (u.mustChangePassword) return const RouteSettings(name: Routes.changePassword);
    if (auth.locked) return const RouteSettings(name: Routes.pin);
    return roles.contains(u.role) ? null : RouteSettings(name: AuthService.homeRoute(u));
  }
}
