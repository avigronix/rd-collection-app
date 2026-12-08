import 'package:flutter/services.dart';
import 'package:get/get.dart';

import '../../core/strings.dart';
import '../../services/api_client.dart';
import '../../services/auth_service.dart';

/// PIN screen ke 3 kaam: set (naya + dobara), verify (naye phone par purana PIN, server se), unlock (app kholna).
class PinController extends GetxController {
  final mode = 'unlock'.obs; // set | confirm | verify | unlock
  final entered = ''.obs;
  final error = ''.obs;
  final busy = false.obs;
  String _first = '';

  AuthService get _auth => Get.find<AuthService>();

  @override
  void onInit() {
    super.onInit();
    _auth.pinMode().then((m) => mode.value = m);
  }

  String get title => switch (mode.value) {
        'set' => S.pinSetTitle,
        'confirm' => S.pinConfirmTitle,
        'verify' => S.pinVerifyTitle,
        _ => S.pinUnlockTitle,
      };

  String get info => switch (mode.value) {
        'set' => S.pinSetInfo,
        'verify' => S.pinVerifyInfo,
        _ => '',
      };

  void digit(String d) {
    if (busy.value || entered.value.length >= 4) return;
    error.value = '';
    entered.value += d;
    if (entered.value.length == 4) _done(entered.value);
  }

  void back() {
    if (entered.value.isNotEmpty) entered.value = entered.value.substring(0, entered.value.length - 1);
  }

  Future<void> _done(String pin) async {
    switch (mode.value) {
      case 'set':
        _first = pin;
        mode.value = 'confirm';
        entered.value = '';
      case 'confirm':
        if (pin != _first) {
          _fail(S.pinNotSame);
          mode.value = 'set';
          return;
        }
        await _run(() => _auth.setPin(pin));
      case 'verify':
        await _run(() => _auth.verifyPinOnServer(pin));
      default:
        final problem = await _auth.unlock(pin);
        if (problem != null) return _fail(problem);
        await _open();
    }
  }

  Future<void> _run(Future<void> Function() action) async {
    busy.value = true;
    try {
      await action();
      await _open();
    } on AppError catch (e) {
      _fail(e.message);
    } finally {
      busy.value = false;
    }
  }

  Future<void> _open() async {
    HapticFeedback.lightImpact();
    Get.offAllNamed(await _auth.nextRoute());
  }

  void _fail(String message) {
    HapticFeedback.heavyImpact();
    error.value = message;
    entered.value = '';
  }

  /// PIN bhool gaye: dobara login (phone ka data/sync baaki entries rehti hain).
  Future<void> forgot() => _auth.sessionExpired();
}
