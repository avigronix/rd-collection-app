import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

import '../core/config.dart';
import '../core/strings.dart';

/// Server ki galti, sirf Hinglish message ke saath. Controller sirf `message` dikhata hai.
class AppError implements Exception {
  final String message;
  final int? status; // HTTP status (null = net/server tak pahunche hi nahi)
  final String? code; // jaise "password_required"
  const AppError(this.message, {this.status, this.code});

  bool get isOffline => status == null;

  @override
  String toString() => message;
}

/// dio ka setup SIRF yahan: base URL, timeout, token + phone id headers, 401 par token refresh, error => AppError.
/// Ise sirf ApiService use karta hai.
class ApiClient {
  ApiClient({String? baseUrl})
      : dio = Dio(BaseOptions(
          baseUrl: baseUrl ?? Config.serverUrl,
          connectTimeout: Config.connectTimeout,
          receiveTimeout: Config.receiveTimeout,
          headers: {if (!kIsWeb) 'Accept-Encoding': 'gzip'}, // browser khud gzip karta hai
        )) {
    dio.interceptors.add(InterceptorsWrapper(onRequest: _addHeaders, onError: _onError));
  }

  final Dio dio;

  // AuthService inhe bharta hai
  String? accessToken;
  String? refreshToken;
  String deviceId = '';

  /// Naya token mila (refresh se) — AuthService save kare.
  Future<void> Function(Map<String, dynamic> tokens)? onTokens;

  /// Refresh bhi fail / admin ne block kiya — AuthService user ko login par bheje (message ke saath).
  Future<void> Function([String? message])? onSessionExpired;

  void _addHeaders(RequestOptions o, RequestInterceptorHandler h) {
    o.headers['X-Device-Id'] = deviceId;
    if (accessToken != null && o.extra['noAuth'] != true) {
      o.headers['Authorization'] = 'Bearer $accessToken';
    }
    h.next(o);
  }

  Future<void>? _refreshing;

  Future<void> _onError(DioException e, ErrorInterceptorHandler h) async {
    final o = e.requestOptions;
    final body = e.response?.data;
    if (e.response?.statusCode == 403 && body is Map && body['detail'] is Map &&
        (body['detail'] as Map)['code'] == 'account_inactive' && o.extra['noAuth'] != true) {
      await onSessionExpired?.call((body['detail'] as Map)['message'].toString()); // admin ne block kiya
      return h.next(e);
    }
    final canRefresh = e.response?.statusCode == 401 && refreshToken != null && o.extra['noAuth'] != true &&
        o.extra['retried'] != true;
    if (!canRefresh) return h.next(e);
    try {
      _refreshing ??= _refresh().whenComplete(() => _refreshing = null);
      await _refreshing;
      o.extra['retried'] = true;
      o.headers['Authorization'] = 'Bearer $accessToken';
      return h.resolve(await dio.fetch(o));
    } on DioException catch (err) {
      if (err.response?.statusCode == 401 || err.response?.statusCode == 403) {
        await onSessionExpired?.call(err.response?.statusCode == 403 ? toAppError(err).message : null);
      }
      return h.next(e);
    }
  }

  Future<void> _refresh() async {
    final r = await dio.post('/api/auth/refresh',
        data: {'refresh_token': refreshToken}, options: Options(extra: {'noAuth': true}));
    final data = Map<String, dynamic>.from(r.data as Map);
    accessToken = data['access_token'] as String;
    refreshToken = data['refresh_token'] as String;
    await onTokens?.call(data);
  }

  /// Ek request chalao; har galti AppError ban jaati hai.
  Future<dynamic> send(String method, String path,
      {Object? data, Map<String, dynamic>? query, bool noAuth = false, Duration? timeout}) async {
    try {
      final r = await dio.request(path,
          data: data,
          queryParameters: query?..removeWhere((k, v) => v == null),
          options: Options(method: method, extra: {'noAuth': noAuth}, receiveTimeout: timeout, sendTimeout: timeout));
      return r.data;
    } on DioException catch (e) {
      throw toAppError(e);
    }
  }

  /// File bhejo (statement upload): multipart form. bytes = file, fields = baaki form ke khaane.
  Future<dynamic> upload(String path, {required List<int> bytes, required String fileName,
      Map<String, dynamic> fields = const {}}) {
    final form = FormData.fromMap({
      ...fields..removeWhere((k, v) => v == null),
      'file': MultipartFile.fromBytes(bytes, filename: fileName),
    });
    return send('POST', path, data: form, timeout: Config.uploadTimeout);
  }

  /// DioException => Hinglish AppError (server ka "detail" jaisa ka taisa).
  static AppError toAppError(DioException e) {
    final status = e.response?.statusCode;
    if (status == null) {
      final noNet = e.type == DioExceptionType.connectionError || e.type == DioExceptionType.connectionTimeout;
      return AppError(noNet ? S.noInternet : S.serverDown);
    }
    final body = e.response?.data;
    final detail = body is Map ? body['detail'] : null;
    if (detail is String) return AppError(detail, status: status);
    if (detail is Map) {
      return AppError((detail['message'] ?? S.somethingWrong).toString(), status: status, code: detail['code']?.toString());
    }
    if (detail is List && status == 422) return AppError(S.badData, status: status);
    if (status == 401) return AppError(S.sessionExpired, status: status);
    if (status >= 500) return AppError(S.serverDown, status: status);
    return AppError(S.somethingWrong, status: status);
  }
}
