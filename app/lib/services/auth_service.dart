import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:get/get.dart';
import 'package:uuid/uuid.dart';

import '../core/config.dart';
import '../core/routes.dart';
import '../core/strings.dart';
import '../core/ui.dart';
import '../models/user.dart';
import 'api_client.dart';
import 'background_sync.dart';
import 'api_service.dart';
import 'local_db.dart';

/// Login, tokens, role, app PIN, lock, logout. Tokens aur PIN sirf secure storage me.
class AuthService extends GetxService with WidgetsBindingObserver {
  AuthService(this.api, this.db, {FlutterSecureStorage? storage}) : storage = storage ?? const FlutterSecureStorage();

  final ApiService api;
  final LocalDb db;
  final FlutterSecureStorage storage;

  final user = Rxn<User>();
  bool locked = true; // app khulte hi PIN
  DateTime? _pausedAt;

  ApiClient get _client => api.client;

  // ---------------------------------------------------------------- start

  Future<AuthService> init() async {
    var deviceId = await storage.read(key: 'device_id');
    if (deviceId == null) {
      deviceId = const Uuid().v4();
      await storage.write(key: 'device_id', value: deviceId);
    }
    _client.deviceId = deviceId;
    _client.accessToken = await storage.read(key: 'access_token');
    _client.refreshToken = await storage.read(key: 'refresh_token');
    final userJson = await storage.read(key: 'user');
    if (userJson != null && _client.refreshToken != null) {
      user.value = User.fromJson(Map<String, dynamic>.from(jsonDecode(userJson) as Map));
    }
    _client.onTokens = _saveTokens;
    _client.onSessionExpired = sessionExpired;
    WidgetsBinding.instance.addObserver(this);
    return this;
  }

  String get deviceId => _client.deviceId;

  /// Ab kaunsi screen: login / naya password / PIN / role ka home.
  Future<String> nextRoute() async {
    final u = user.value;
    if (u == null) return Routes.login;
    if (u.mustChangePassword) return Routes.changePassword;
    if (await storage.read(key: 'pin') == null) return Routes.pin;
    if (locked) return Routes.pin;
    return homeRoute(u);
  }

  static String homeRoute(User u) =>
      u.isAdmin ? Routes.adminHome : (u.isCollector ? Routes.collectorHome : Routes.customerHome);

  /// PIN screen ka kaam: naya banana (set), naye phone par purana daalna (verify), ya app kholna (unlock).
  Future<String> pinMode() async {
    if (await storage.read(key: 'pin') != null) return 'unlock';
    return (user.value?.pinSet ?? false) ? 'verify' : 'set';
  }

  // ---------------------------------------------------------------- login

  Future<void> login({required String mobile, String? password, String? pin}) async {
    final pending = await db.outboxCount();
    final lastMobile = await storage.read(key: 'last_mobile');
    if (pending > 0 && lastMobile != null && lastMobile != mobile) {
      throw AppError('Is phone me $lastMobile ki $pending entry sync baaki hain. Pehle usi number se login karke sync karein.');
    }
    final data = await api.login(
        mobile: mobile, password: password, pin: pin, deviceModel: kIsWeb ? 'web' : defaultTargetPlatform.name);
    if (lastMobile != null && lastMobile != mobile) {
      await db.clearAll(); // doosra user: purane user ka data phone se hatao
    }
    await _saveTokens(data);
    await storage.write(key: 'last_mobile', value: mobile);
    await storage.delete(key: 'pin');
    if (pin != null) {
      await storage.write(key: 'pin', value: pin); // customer: login PIN hi app PIN
    }
    locked = false;
  }

  Future<void> _saveTokens(Map<String, dynamic> data) async {
    _client.accessToken = data['access_token'] as String;
    _client.refreshToken = data['refresh_token'] as String;
    await storage.write(key: 'access_token', value: _client.accessToken);
    await storage.write(key: 'refresh_token', value: _client.refreshToken);
    if (data['user'] != null) {
      final u = User.fromJson(Map<String, dynamic>.from(data['user'] as Map));
      user.value = u;
      await storage.write(key: 'user', value: jsonEncode(u.toJson()));
    }
  }

  Future<void> changePassword(String oldPassword, String newPassword) async {
    await _saveTokens(await api.changePassword(oldPassword, newPassword));
  }

  // ---------------------------------------------------------------- PIN

  /// Naya PIN: server par bhi (doosre phone par kaam aaye) + phone me.
  Future<void> setPin(String pin) async {
    await api.setPin(pin);
    await storage.write(key: 'pin', value: pin);
    locked = false;
  }

  /// PIN badlo (purana PIN zaroori). Customer: yahi login PIN bhi hai.
  Future<void> changePin(String oldPin, String pin) async {
    await api.setPin(pin, oldPin: oldPin);
    await storage.write(key: 'pin', value: pin);
  }

  /// Naye phone par pehle se bana PIN: server se check, phir phone me.
  Future<void> verifyPinOnServer(String pin) async {
    await api.verifyPin(pin);
    await storage.write(key: 'pin', value: pin);
    locked = false;
  }

  /// App kholna: PIN phone me hi check hota hai (bina net bhi). 5 galat => 15 minute ruko.
  /// Returns null = khul gaya, warna galti ka message.
  Future<String?> unlock(String pin) async {
    final until = DateTime.tryParse(await storage.read(key: 'pin_lock_until') ?? '');
    if (until != null && DateTime.now().isBefore(until)) {
      return S.pinLocked(until.difference(DateTime.now()).inMinutes + 1);
    }
    if (pin == await storage.read(key: 'pin')) {
      await storage.delete(key: 'pin_wrong');
      await storage.delete(key: 'pin_lock_until');
      locked = false;
      return null;
    }
    final wrong = int.parse(await storage.read(key: 'pin_wrong') ?? '0') + 1;
    if (wrong >= Config.maxWrongPin) {
      await storage.write(key: 'pin_lock_until', value: DateTime.now().add(Config.pinLockTime).toIso8601String());
      await storage.delete(key: 'pin_wrong');
      return S.pinLocked(Config.pinLockTime.inMinutes);
    }
    await storage.write(key: 'pin_wrong', value: '$wrong');
    return S.pinLeft(Config.maxWrongPin - wrong);
  }

  // ---------------------------------------------------------------- lock after 10 minutes in background

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.paused || state == AppLifecycleState.hidden) {
      _pausedAt ??= DateTime.now();
    } else if (state == AppLifecycleState.resumed) {
      final away = _pausedAt == null ? Duration.zero : DateTime.now().difference(_pausedAt!);
      _pausedAt = null;
      if (user.value != null && !locked && away >= Config.lockAfter) {
        locked = true;
        Get.offAllNamed(Routes.pin);
      }
    }
  }

  // ---------------------------------------------------------------- logout

  /// Phone me sync baaki entries ho to logout nahi (entry kabhi na khoye).
  Future<void> logout() async {
    if (await db.outboxCount() > 0) throw const AppError(S.syncPendingLogout);
    await db.clearAll();
    await _clearSession();
    await storage.delete(key: 'last_mobile');
    await BackgroundSync.stop();
    Get.offAllNamed(Routes.login);
  }

  /// Token band (password reset / block): dobara login. Phone ka data aur outbox rehta hai.
  Future<void> sessionExpired([String? message]) async {
    await _clearSession();
    if (Get.context == null) return; // background sync: koi screen nahi
    Get.offAllNamed(Routes.login);
    Get.snackbar(S.loginTitle, message ?? S.sessionExpired);
  }

  Future<void> _clearSession() async {
    for (final k in ['access_token', 'refresh_token', 'user', 'pin', 'pin_wrong', 'pin_lock_until']) {
      await storage.delete(key: k);
    }
    _client.accessToken = null;
    _client.refreshToken = null;
    user.value = null;
    locked = true;
  }

  @override
  void onClose() {
    WidgetsBinding.instance.removeObserver(this);
    super.onClose();
  }
}
