import 'dart:io';

import 'package:dio/dio.dart';
import 'package:dio/io.dart';

import '../models/app_user.dart';
import '../models/inbound_model.dart';
import '../models/panel_config.dart';

class BackendApiException implements Exception {
  final String message;
  BackendApiException(this.message);

  @override
  String toString() => message;
}

class BackendApiService {
  Dio _client(String baseUrl, {String? token}) {
    var normalized = baseUrl.trim();
    while (normalized.endsWith('/')) {
      normalized = normalized.substring(0, normalized.length - 1);
    }
    if (normalized.isEmpty) {
      throw BackendApiException(
        'آدرس سرور بک‌اند تنظیم نشده است. از آیکون تنظیمات بالا آدرس سرور را وارد کنید.',
      );
    }

    final dio = Dio(
      BaseOptions(
        baseUrl: normalized,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 20),
        headers: {
          'Accept': 'application/json',
          'Content-Type': 'application/json',
          if (token != null && token.isNotEmpty) 'Authorization': 'Bearer $token',
        },
        validateStatus: (s) => s != null && s < 600,
      ),
    );

    dio.httpClientAdapter = IOHttpClientAdapter(
      createHttpClient: () {
        final client = HttpClient();
        client.badCertificateCallback = (_, __, ___) => true;
        return client;
      },
    );
    return dio;
  }

  Map<String, dynamic> _unwrap(Response res) {
    final data = res.data is Map<String, dynamic>
        ? res.data as Map<String, dynamic>
        : <String, dynamic>{};
    if ((res.statusCode ?? 500) >= 400) {
      throw BackendApiException(
        data['error']?.toString() ?? 'خطای سرور (کد ${res.statusCode})',
      );
    }
    return data;
  }

  Future<bool> checkHealth(String baseUrl) async {
    try {
      final res = await _client(baseUrl).get('/health');
      return res.statusCode == 200;
    } catch (_) {
      return false;
    }
  }

  // -------------------- USER AUTH --------------------

  Future<void> registerUser({
    required String baseUrl,
    required String username,
    required String emailOrPhone,
    required String password,
  }) async {
    try {
      final res = await _client(baseUrl).post('/api/auth/register', data: {
        'username': username.trim(),
        'emailOrPhone': emailOrPhone.trim(),
        'password': password,
      });
      _unwrap(res);
    } on DioException catch (e) {
      throw BackendApiException('خطا در ارتباط با سرور: ${e.message}');
    }
  }

  Future<({String token, AppUser user})> loginUser({
    required String baseUrl,
    required String username,
    required String password,
  }) async {
    try {
      final res = await _client(baseUrl).post('/api/auth/login', data: {
        'username': username.trim(),
        'password': password,
      });
      final data = _unwrap(res);
      return (
        token: data['token'] as String,
        user: AppUser.fromJson(data['user'] as Map<String, dynamic>),
      );
    } on DioException catch (e) {
      throw BackendApiException('خطا در ارتباط با سرور: ${e.message}');
    }
  }

  Future<({AppUser user, List<ClientTraffic> traffics})> fetchUserMe({
    required String baseUrl,
    required String token,
  }) async {
    try {
      final res = await _client(baseUrl, token: token).get('/api/user/me');
      final data = _unwrap(res);
      final user = AppUser.fromJson(data['user'] as Map<String, dynamic>);
      final traffics = (data['traffics'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(ClientTraffic.fromJson)
          .toList();
      return (user: user, traffics: traffics);
    } on DioException catch (e) {
      throw BackendApiException('خطا در دریافت اطلاعات کاربر: ${e.message}');
    }
  }

  // -------------------- ADMIN --------------------

  Future<({String token, PanelConfig panelConfig})> loginAdmin({
    required String baseUrl,
    required String username,
    required String password,
  }) async {
    try {
      final res = await _client(baseUrl).post('/api/admin/login', data: {
        'username': username.trim(),
        'password': password,
      });
      final data = _unwrap(res);
      return (
        token: data['token'] as String,
        panelConfig:
            PanelConfig.fromJson(data['panelConfig'] as Map<String, dynamic>),
      );
    } on DioException catch (e) {
      throw BackendApiException('خطا در ارتباط با سرور: ${e.message}');
    }
  }

  Future<void> updateAdminCredentials({
    required String baseUrl,
    required String token,
    required String username,
    required String password,
  }) async {
    try {
      final res = await _client(baseUrl, token: token).put(
        '/api/admin/credentials',
        data: {'username': username.trim(), 'password': password},
      );
      _unwrap(res);
    } on DioException catch (e) {
      throw BackendApiException('خطا در تغییر رمز ادمین: ${e.message}');
    }
  }

  Future<PanelConfig> getAdminPanel({
    required String baseUrl,
    required String token,
  }) async {
    final res = await _client(baseUrl, token: token).get('/api/admin/panel');
    final data = _unwrap(res);
    return PanelConfig.fromJson(data['panelConfig'] as Map<String, dynamic>);
  }

  Future<({PanelConfig panelConfig, List<XuiInbound> inbounds})>
      connectAdminPanel({
    required String baseUrl,
    required String token,
    required PanelConfig config,
  }) async {
    try {
      final res = await _client(baseUrl, token: token).post(
        '/api/admin/panel/connect',
        data: config.toJson(),
      );
      final data = _unwrap(res);
      final panel =
          PanelConfig.fromJson(data['panelConfig'] as Map<String, dynamic>);
      final inbounds = (data['inbounds'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(XuiInbound.fromJson)
          .toList();
      return (panelConfig: panel, inbounds: inbounds);
    } on DioException catch (e) {
      throw BackendApiException('خطا در اتصال به پنل 3x-ui: ${e.message}');
    }
  }

  Future<({List<XuiInbound> inbounds, List<int> selectedInboundIds})>
      fetchAdminInbounds({
    required String baseUrl,
    required String token,
  }) async {
    try {
      final res = await _client(baseUrl, token: token).get('/api/admin/inbounds');
      final data = _unwrap(res);
      final inbounds = (data['inbounds'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(XuiInbound.fromJson)
          .toList();
      final selected = (data['selectedInboundIds'] as List<dynamic>? ?? [])
          .map((e) => (e as num).toInt())
          .toList();
      return (inbounds: inbounds, selectedInboundIds: selected);
    } on DioException catch (e) {
      throw BackendApiException('خطا در دریافت اینباندها: ${e.message}');
    }
  }

  Future<PanelConfig> updateSelectedInbounds({
    required String baseUrl,
    required String token,
    required List<int> selectedInboundIds,
  }) async {
    final res = await _client(baseUrl, token: token).put(
      '/api/admin/inbounds/selection',
      data: {'selectedInboundIds': selectedInboundIds},
    );
    final data = _unwrap(res);
    return PanelConfig.fromJson(data['panelConfig'] as Map<String, dynamic>);
  }

  Future<List<AppUser>> fetchAdminUsers({
    required String baseUrl,
    required String token,
  }) async {
    try {
      final res = await _client(baseUrl, token: token).get('/api/admin/users');
      final data = _unwrap(res);
      return (data['users'] as List<dynamic>? ?? [])
          .whereType<Map<String, dynamic>>()
          .map(AppUser.fromJson)
          .toList();
    } on DioException catch (e) {
      throw BackendApiException('خطا در دریافت لیست کاربران: ${e.message}');
    }
  }

  Future<AppUser> approveUser({
    required String baseUrl,
    required String token,
    required String userId,
    required int trafficGb,
    required int expiryDays,
  }) async {
    try {
      final res = await _client(baseUrl, token: token).post(
        '/api/admin/users/$userId/approve',
        data: {'trafficGb': trafficGb, 'expiryDays': expiryDays},
      );
      final data = _unwrap(res);
      return AppUser.fromJson(data['user'] as Map<String, dynamic>);
    } on DioException catch (e) {
      throw BackendApiException('خطا در تایید کاربر: ${e.message}');
    }
  }

  Future<AppUser> rejectUser({
    required String baseUrl,
    required String token,
    required String userId,
  }) async {
    final res = await _client(baseUrl, token: token)
        .post('/api/admin/users/$userId/reject');
    final data = _unwrap(res);
    return AppUser.fromJson(data['user'] as Map<String, dynamic>);
  }

  Future<AppUser> revokeUser({
    required String baseUrl,
    required String token,
    required String userId,
  }) async {
    final res = await _client(baseUrl, token: token)
        .post('/api/admin/users/$userId/revoke');
    final data = _unwrap(res);
    return AppUser.fromJson(data['user'] as Map<String, dynamic>);
  }
}
