import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';
import 'package:uuid/uuid.dart';

import '../../core/formatters.dart';
import '../../core/routes.dart';
import '../../core/strings.dart';
import '../../models/customer.dart';
import '../../models/rd_account.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/local_db.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// Customer ka page: pehle phone ka data (turant, offline bhi), phir net ho to server se taaza.
class CustomerDetailController extends GetxController {
  late final int id = int.parse(Get.parameters['id'] ?? '0');

  final customer = Rxn<Customer>();
  final accounts = <RdAccount>[].obs;
  final payers = <Map<String, dynamic>>[].obs;
  final payersLoaded = false.obs;
  final error = ''.obs;
  final savingMobile = false.obs;
  final sharing = false.obs;

  ApiService get _api => Get.find<ApiService>();
  LocalDb get _db => Get.find<LocalDb>();
  SyncService get _sync => Get.find<SyncService>();
  bool get isAdmin => Get.find<AuthService>().user.value?.isAdmin ?? false;

  /// "Statement baaki": collector ne "Online diya" bataya, bank statement me abhi nahi aaya (baaki kam nahi hota).
  String get claimsPending => '${customer.value?.json['claims_pending'] ?? '0'}';

  /// Online (statement baaki) jodne ke baad kitna baaki bachega (andaza); null = sab jama.
  String? get baakiAfterClaims {
    final left = accounts.fold(0, (s, a) => s + a.baakiPaise) - (Fmt.toPaise(claimsPending) ?? 0);
    return left > 0 ? Fmt.rupees(Fmt.paiseToText(left)) : null;
  }

  @override
  void onInit() {
    super.onInit();
    load();
  }

  Future<void> load() async {
    await _readLocal();
    await refreshFromServer();
  }

  Future<void> _readLocal() async {
    final rows = await _db.query('customers', where: 'id = ?', args: [id]);
    if (rows.isNotEmpty) customer.value = Customer.fromDb(rows.first);
    final accs = await _db.query('rd_accounts', where: 'customer_id = ?', args: [id], orderBy: 'serial_no');
    accounts.assignAll(accs.map(RdAccount.fromDb));
  }

  /// Net hai to taaza data; nahi hai to phone wala hi dikhta rahe (galti sirf tab jab phone me bhi kuch nahi).
  Future<void> refreshFromServer() async {
    if (id < 0) return; // phone par bana, abhi server par nahi (sync ke baad aayega)
    try {
      await _sync.saveCustomer(await _api.getCustomer(id));
      error.value = '';
      await _readLocal();
      if (customer.value == null || !customer.value!.active) {
        error.value = S.notFound;
      }
    } on AppError catch (e) {
      if (customer.value == null) error.value = e.message;
    }
    if (isAdmin) _loadPayers();
  }

  /// Galat juda payer hatao.
  Future<void> forgetPayer(Map<String, dynamic> p) async {
    try {
      await _api.forgetPayer(p['id'] as int);
      payers.remove(p);
      toast(S.payerForgotten);
    } on AppError catch (e) {
      toast(e.message);
    }
  }

  Future<void> _loadPayers() async {
    try {
      final page = await _api.getPayers(customerId: id);
      payers.assignAll((page['items'] as List).map((e) => Map<String, dynamic>.from(e as Map)));
      payersLoaded.value = true;
    } on AppError {
      payersLoaded.value = false; // net nahi — ye hissa chhupa rahega
    }
  }

  /// Mobile baad me (sirf jab khaali ho; isi se QR banta hai). Net => server; nahi => outbox (sync par).
  Future<void> setMobile(String mobile) async {
    if (savingMobile.value) return;
    savingMobile.value = true;
    try {
      final c = customer.value!;
      try {
        if (c.localOnly) throw const AppError(''); // server par abhi bana hi nahi => sync se
        await _sync.saveCustomer(await _api.setCustomerMobile(id, mobile));
        toast(S.mobileSaved);
      } on AppError catch (e) {
        if (!e.isOffline) return toast(e.message);
        await _db.outboxAdd(const Uuid().v4(), 'customer_mobile',
            {if (c.localOnly) 'customer_client_id': c.clientId else 'customer_id': id, 'mobile': mobile});
        await _db.insert('customers', Customer.fromJson({...c.json, 'mobile': mobile}).toDb());
        await _sync.refreshPending();
        toast(S.mobileQueued);
      }
      await _readLocal();
    } finally {
      savingMobile.value = false;
    }
  }

  Future<void> openQr() => Get.toNamed(Routes.qr(id))!;

  /// Bina login khata dekhne ka link (WhatsApp/SMS par bhejne ke liye).
  /// newLink=true => naya link, purana band (galat haath me chala gaya ho to).
  Future<void> shareStatementLink({bool newLink = false}) async {
    if (sharing.value) return;
    sharing.value = true;
    try {
      final url = await _api.shareLink(id, newLink: newLink);
      await SharePlus.instance.share(ShareParams(text: S.shareLinkText(customer.value?.name ?? '', url)));
    } on AppError catch (e) {
      toast(e.message);
    } finally {
      sharing.value = false;
    }
  }

  /// Admin: customer ka login PIN (4 digit) set karo. Net chahiye.
  Future<void> setPin(String pin) async {
    try {
      await _api.setCustomerPin(id, pin);
      toast(S.pinSaved);
    } on AppError catch (e) {
      toast(e.message);
    }
  }

  Future<void> edit() async {
    if (await Get.toNamed(Routes.customerFormFor(id)) == true) await load();
  }

  Future<void> newAccount() async {
    await Get.toNamed(Routes.accountFormNew(id));
    await load();
  }

  /// "+ Entry": customer ki entry (saare khaton me apne aap). Collector: koi chalu khata ho tabhi.
  bool get canEntry => isAdmin ? accounts.isNotEmpty : accounts.any((a) => !a.isBand);

  Future<void> newEntry() async {
    await Get.toNamed(Routes.entryFor(id));
    await _readLocal();
  }

  Future<void> openAccount(RdAccount a) async {
    await Get.toNamed(Routes.account(a.id));
    await load();
  }
}
