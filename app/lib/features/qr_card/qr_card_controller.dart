import 'dart:convert';
import 'dart:ui' as ui;

import 'package:flutter/rendering.dart';
import 'package:get/get.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/strings.dart';
import '../../core/ui.dart';
import '../../models/customer.dart';
import '../../models/rd_account.dart';
import '../../services/api_client.dart';
import '../../services/api_service.dart';
import '../../services/auth_service.dart';
import '../../services/local_db.dart';
import '../../services/sync_service.dart';
import '../../widgets/states.dart';

/// QR card: UPI link server se (owner ki UPI ID Settings me); ek baar aaya to phone me rehta hai (offline bhi).
class QrCardController extends GetxController {
  late final int id = int.parse(Get.parameters['id'] ?? '0');

  final cardKey = GlobalKey();
  final account = Rxn<RdAccount>();
  final customer = Rxn<Customer>();
  final qr = Rxn<Map<String, dynamic>>();
  final error = ''.obs;
  final sharing = false.obs;

  ApiService get _api => Get.find<ApiService>();
  LocalDb get _db => Get.find<LocalDb>();
  String get _cacheKey => 'qr_$id';

  @override
  void onInit() {
    super.onInit();
    load();
  }

  bool get _isCustomer => Get.find<AuthService>().user.value?.isCustomer ?? false;

  Future<void> load() async {
    error.value = '';
    if (_isCustomer) return _loadForCustomer();
    final rows = await _db.query('rd_accounts', where: 'id = ?', args: [id]);
    if (rows.isNotEmpty) {
      account.value = RdAccount.fromDb(rows.first);
      final c = await _db.query('customers', where: 'id = ?', args: [account.value!.customerId]);
      if (c.isNotEmpty) customer.value = Customer.fromDb(c.first);
    }
    final cached = await _db.getMeta(_cacheKey);
    if (cached != null) qr.value = Map<String, dynamic>.from(jsonDecode(cached) as Map);
    try {
      final data = await _api.getQr(id);
      qr.value = data;
      await _db.setMeta(_cacheKey, jsonEncode(data));
    } on AppError catch (e) {
      if (qr.value == null) error.value = e.isOffline ? S.qrNeedNet : e.message;
    }
  }

  /// Customer ka apna QR: account + naam pichhli screen se (arguments), QR /api/me se.
  Future<void> _loadForCustomer() async {
    final args = Get.arguments is Map ? Get.arguments as Map : const {};
    if (args['account'] != null) account.value = RdAccount(Map<String, dynamic>.from(args['account'] as Map));
    customer.value = Customer({'id': 0, 'name': args['name'] ?? ''});
    try {
      qr.value = await _api.myQr(id);
    } on AppError catch (e) {
      error.value = e.message;
    }
  }

  bool get canRegenerate => Get.find<AuthService>().user.value?.isAdmin ?? false;
  final regenerating = false.obs;

  /// Admin: naya QR code (purana band). Phone ka account + QR dono naye.
  Future<void> regenerate() async {
    if (regenerating.value) return;
    regenerating.value = true;
    try {
      final acc = await _api.regenerateQr(id);
      await Get.find<SyncService>().saveAccount(acc);
      await _db.setMeta(_cacheKey, null);
      qr.value = null;
      await load();
      toast(S.qrRegenerated);
    } on AppError catch (e) {
      toast(e.message);
    } finally {
      regenerating.value = false;
    }
  }

  /// Card ki photo (PNG) bana kar WhatsApp/SMS/kahin bhi bhejo.
  Future<void> share() async {
    if (sharing.value || qr.value == null) return;
    sharing.value = true;
    try {
      final boundary = cardKey.currentContext!.findRenderObject()! as RenderRepaintBoundary;
      final image = await boundary.toImage(pixelRatio: 3);
      final bytes = await image.toByteData(format: ui.ImageByteFormat.png);
      final code = qr.value!['code'] as String;
      await SharePlus.instance.share(ShareParams(
        files: [XFile.fromData(bytes!.buffer.asUint8List(), mimeType: 'image/png', name: 'QR_$code.png')],
        fileNameOverrides: ['QR_$code.png'],
        text: S.qrShareText(customer.value?.name ?? '', code),
      ));
    } catch (_) {
      toast(S.somethingWrong);
    } finally {
      sharing.value = false;
    }
  }
}
