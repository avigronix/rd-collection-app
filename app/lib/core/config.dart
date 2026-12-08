import 'package:flutter/foundation.dart';

import 'brand.dart';

/// Chhoti settings (feature code yahin se padhe).
class Config {
  Config._();

  /// Server ka pata. Order: --dart-define=SERVER_URL=... > development me laptop (127.0.0.1) > Brand.serverUrl.
  /// Asli phone se laptop ka server: flutter run --dart-define=SERVER_URL=http://LAPTOP_WIFI_IP:8000
  static const _defined = String.fromEnvironment('SERVER_URL');
  static String get serverUrl =>
      _defined.isNotEmpty ? _defined : (kDebugMode ? 'http://127.0.0.1:8000' : Brand.serverUrl);

  static const pageSize = 20;
  static const connectTimeout = Duration(seconds: 15);
  static const receiveTimeout = Duration(seconds: 30);
  static const uploadTimeout = Duration(seconds: 120);

  static const lockAfter = Duration(minutes: 10); // background me itni der => PIN maango
  static const maxWrongPin = 5;
  static const pinLockTime = Duration(minutes: 15);
  static const searchDebounce = Duration(milliseconds: 300);
}
