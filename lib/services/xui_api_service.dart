import 'dart:convert';
import 'dart:io';

import 'package:cookie_jar/cookie_jar.dart';
import 'package:dio/dio.dart';
import 'package:dio/io.dart';
import 'package:dio_cookie_manager/dio_cookie_manager.dart';
import 'package:uuid/uuid.dart';

import '../models/inbound_model.dart';
import '../models/panel_config.dart';
import '../models/vpn_config.dart';

class XuiApiException implements Exception {
  final String message;
  XuiApiException(this.message);

  @override
  String toString() => message;
}

class XuiApiService {
  final CookieJar _cookieJar = CookieJar();
  final Uuid _uuid = const Uuid();

  Dio _createDio(PanelConfig config) {
    final dio = Dio(
      BaseOptions(
        baseUrl: config.normalizedBaseUrl,
        connectTimeout: const Duration(seconds: 12),
        receiveTimeout: const Duration(seconds: 15),
        headers: {
          'Accept': 'application/json',
        },
        validateStatus: (status) => status != null && status < 500,
      ),
    );
    dio.interceptors.add(CookieManager(_cookieJar));

    if (config.allowSelfSignedCert) {
      dio.httpClientAdapter = IOHttpClientAdapter(
        createHttpClient: () {
          final client = HttpClient();
          client.badCertificateCallback = (cert, host, port) => true;
          return client;
        },
      );
    }
    return dio;
  }

  /// Authenticates against 3x-ui POST /login and stores the session cookie.
  Future<bool> login(PanelConfig config) async {
    if (config.normalizedBaseUrl.isEmpty) {
      throw XuiApiException('آدرس پنل وارد نشده است.');
    }
    final dio = _createDio(config);
    try {
      final response = await dio.post(
        '/login',
        data: {
          'username': config.username.trim(),
          'password': config.password,
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );

      final data = _decodeResponse(response.data);
      if (response.statusCode == 200 && data['success'] == true) {
        return true;
      }
      final msg = data['msg']?.toString() ?? 'نام کاربری یا رمز عبور پنل اشتباه است.';
      throw XuiApiException(msg);
    } on DioException catch (e) {
      throw XuiApiException('خطا در اتصال به سرور پنل: ${e.message}');
    }
  }

  /// Fetches all inbounds from 3x-ui GET /panel/api/inbounds/list.
  Future<List<XuiInbound>> getInbounds(PanelConfig config) async {
    final dio = _createDio(config);
    await login(config);
    try {
      final response = await dio.get('/panel/api/inbounds/list');
      final data = _decodeResponse(response.data);
      if (data['success'] != true) {
        throw XuiApiException(data['msg']?.toString() ?? 'خطا در دریافت اینباندها');
      }
      final list = data['obj'] as List<dynamic>? ?? [];
      return list
          .whereType<Map<String, dynamic>>()
          .map(XuiInbound.fromJson)
          .toList();
    } on DioException catch (e) {
      throw XuiApiException('خطا در دریافت لیست اینباندها: ${e.message}');
    }
  }

  /// Provisions a dedicated client on every selected inbound in 3x-ui
  /// and returns the user-specific VpnConfigItems (vless/vmess/trojan/ss links).
  Future<List<VpnConfigItem>> provisionUserOnInbounds({
    required PanelConfig config,
    required List<XuiInbound> selectedInbounds,
    required String username,
    required String subId,
    required int trafficLimitGb,
    required int expiryTimestampMs,
  }) async {
    if (selectedInbounds.isEmpty) {
      throw XuiApiException('هیچ اینباندی برای ساخت کاربر انتخاب نشده است.');
    }

    final dio = _createDio(config);
    await login(config);

    final totalBytes = trafficLimitGb > 0
        ? trafficLimitGb * 1024 * 1024 * 1024
        : 0;

    final createdConfigs = <VpnConfigItem>[];
    final host = config.serverHost;

    for (final inbound in selectedInbounds) {
      if (!inbound.enable || !inbound.isSupportedProtocol) continue;

      final clientUuid = _uuid.v4();
      final sanitizedUser = username.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '');
      final uniqueEmail = '${sanitizedUser}_in${inbound.id}_${subId.substring(0, 4)}';

      final clientPayload = _buildClientPayload(
        inbound: inbound,
        clientUuid: clientUuid,
        email: uniqueEmail,
        subId: subId,
        totalBytes: totalBytes,
        expiryTimestampMs: expiryTimestampMs,
        limitIp: config.defaultLimitIp,
      );

      final response = await dio.post(
        '/panel/api/inbounds/addClient',
        data: {
          'id': inbound.id,
          'settings': jsonEncode({'clients': [clientPayload]}),
        },
        options: Options(contentType: Headers.formUrlEncodedContentType),
      );

      final data = _decodeResponse(response.data);
      if (data['success'] != true) {
        throw XuiApiException(
          'خطا در ساخت کلاینت روی اینباند ${inbound.remark}: ${data['msg'] ?? 'نامشخص'}',
        );
      }

      final clientSecret = (inbound.protocol == 'trojan' || inbound.protocol == 'shadowsocks')
          ? (clientPayload['password'] as String)
          : clientUuid;

      final shareLink = buildConfigLink(
        inbound: inbound,
        serverHost: host,
        clientSecret: clientSecret,
        flow: clientPayload['flow'] as String? ?? '',
        remark: '${inbound.remark} ($username)',
      );

      createdConfigs.add(
        VpnConfigItem(
          id: _uuid.v4(),
          inboundId: inbound.id,
          clientId: clientSecret,
          clientEmail: uniqueEmail,
          remark: inbound.remark,
          protocol: inbound.protocol,
          address: host,
          port: inbound.port,
          shareLink: shareLink,
        ),
      );
    }

    return createdConfigs;
  }

  /// Removes a user's dedicated clients from all their 3x-ui inbounds.
  Future<void> revokeUserFromPanel({
    required PanelConfig config,
    required List<VpnConfigItem> userConfigs,
  }) async {
    final dio = _createDio(config);
    await login(config);

    for (final item in userConfigs) {
      if (item.isManual || item.inboundId <= 0) continue;
      final identifier = (item.protocol == 'vless' || item.protocol == 'vmess')
          ? item.clientId
          : item.clientEmail;
      try {
        await dio.post('/panel/api/inbounds/${item.inboundId}/delClient/$identifier');
      } catch (_) {
        // Continue deleting remaining clients even if one was already removed.
      }
    }
  }

  /// Fetches real-time traffic statistics for a list of client emails from 3x-ui.
  Future<List<ClientTraffic>> getUserTraffics({
    required PanelConfig config,
    required List<String> clientEmails,
  }) async {
    if (clientEmails.isEmpty) return [];
    final dio = _createDio(config);
    await login(config);

    final results = <ClientTraffic>[];
    for (final email in clientEmails) {
      if (email.isEmpty) continue;
      try {
        final response = await dio.get('/panel/api/inbounds/getClientTraffics/$email');
        final data = _decodeResponse(response.data);
        if (data['success'] == true && data['obj'] is Map<String, dynamic>) {
          results.add(ClientTraffic.fromJson(data['obj'] as Map<String, dynamic>));
        }
      } catch (_) {}
    }
    return results;
  }

  Map<String, dynamic> _buildClientPayload({
    required XuiInbound inbound,
    required String clientUuid,
    required String email,
    required String subId,
    required int totalBytes,
    required int expiryTimestampMs,
    required int limitIp,
  }) {
    final proto = inbound.protocol.toLowerCase();
    if (proto == 'vless') {
      final isVisionCapable =
          (inbound.network == 'tcp' || inbound.network == 'raw') &&
              (inbound.security == 'reality' || inbound.security == 'tls');
      return {
        'id': clientUuid,
        'flow': isVisionCapable ? 'xtls-rprx-vision' : '',
        'email': email,
        'limitIp': limitIp,
        'totalGB': totalBytes,
        'expiryTime': expiryTimestampMs,
        'enable': true,
        'tgId': '',
        'subId': subId,
        'reset': 0,
      };
    } else if (proto == 'vmess') {
      return {
        'id': clientUuid,
        'email': email,
        'limitIp': limitIp,
        'totalGB': totalBytes,
        'expiryTime': expiryTimestampMs,
        'enable': true,
        'tgId': '',
        'subId': subId,
        'reset': 0,
      };
    } else if (proto == 'trojan') {
      final password = clientUuid.replaceAll('-', '').substring(0, 16);
      return {
        'password': password,
        'email': email,
        'limitIp': limitIp,
        'totalGB': totalBytes,
        'expiryTime': expiryTimestampMs,
        'enable': true,
        'tgId': '',
        'subId': subId,
        'reset': 0,
      };
    } else {
      // Shadowsocks
      final password = base64Encode(utf8.encode(clientUuid.substring(0, 16)));
      return {
        'method': '',
        'password': password,
        'email': email,
        'limitIp': limitIp,
        'totalGB': totalBytes,
        'expiryTime': expiryTimestampMs,
        'enable': true,
        'tgId': '',
        'subId': subId,
        'reset': 0,
      };
    }
  }

  /// Builds a standard V2Box / Xray-compatible share URI from 3x-ui inbound settings.
  String buildConfigLink({
    required XuiInbound inbound,
    required String serverHost,
    required String clientSecret,
    required String flow,
    required String remark,
  }) {
    final host = inbound.listen.isNotEmpty && inbound.listen != '0.0.0.0'
        ? inbound.listen
        : serverHost;
    final port = inbound.port;
    final network = inbound.network;
    final security = inbound.security;
    final stream = inbound.streamSettings;
    final encodedRemark = Uri.encodeComponent(remark);

    if (inbound.protocol == 'vmess') {
      String wsPath = '';
      String wsHost = '';
      if (network == 'ws' && stream['wsSettings'] is Map) {
        final ws = stream['wsSettings'] as Map;
        wsPath = ws['path']?.toString() ?? '/';
        if (ws['headers'] is Map) {
          wsHost = (ws['headers'] as Map)['Host']?.toString() ?? '';
        } else if (ws['host'] != null) {
          wsHost = ws['host'].toString();
        }
      }
      String sni = '';
      if (security == 'tls' && stream['tlsSettings'] is Map) {
        sni = (stream['tlsSettings'] as Map)['serverName']?.toString() ?? '';
      }
      final vmessObj = {
        'v': '2',
        'ps': remark,
        'add': host,
        'port': port.toString(),
        'id': clientSecret,
        'aid': '0',
        'scy': 'auto',
        'net': network,
        'type': 'none',
        'host': wsHost,
        'path': wsPath,
        'tls': security == 'tls' ? 'tls' : '',
        'sni': sni,
      };
      return 'vmess://${base64Encode(utf8.encode(jsonEncode(vmessObj)))}';
    }

    if (inbound.protocol == 'shadowsocks') {
      final method = inbound.settings['method']?.toString() ?? 'aes-256-gcm';
      final serverPassword = inbound.settings['password']?.toString() ?? '';
      final fullPass = serverPassword.isNotEmpty
          ? '$serverPassword:$clientSecret'
          : clientSecret;
      final userInfo = base64Encode(utf8.encode('$method:$fullPass'));
      return 'ss://$userInfo@$host:$port#$encodedRemark';
    }

    // VLESS & Trojan query parameters
    final params = <String, String>{
      'type': network,
      'security': security,
    };

    if (inbound.protocol == 'vless') {
      params['encryption'] = 'none';
      if (flow.isNotEmpty) params['flow'] = flow;
    }

    if (network == 'ws' && stream['wsSettings'] is Map) {
      final ws = stream['wsSettings'] as Map;
      if (ws['path'] != null) params['path'] = ws['path'].toString();
      if (ws['host'] != null && ws['host'].toString().isNotEmpty) {
        params['host'] = ws['host'].toString();
      } else if (ws['headers'] is Map && (ws['headers'] as Map)['Host'] != null) {
        params['host'] = (ws['headers'] as Map)['Host'].toString();
      }
    } else if (network == 'grpc' && stream['grpcSettings'] is Map) {
      final grpc = stream['grpcSettings'] as Map;
      if (grpc['serviceName'] != null) {
        params['serviceName'] = grpc['serviceName'].toString();
      }
    } else if (network == 'httpupgrade' && stream['httpupgradeSettings'] is Map) {
      final hu = stream['httpupgradeSettings'] as Map;
      if (hu['path'] != null) params['path'] = hu['path'].toString();
      if (hu['host'] != null) params['host'] = hu['host'].toString();
    } else if (network == 'xhttp' && stream['xhttpSettings'] is Map) {
      final xh = stream['xhttpSettings'] as Map;
      if (xh['path'] != null) params['path'] = xh['path'].toString();
      if (xh['host'] != null) params['host'] = xh['host'].toString();
      if (xh['mode'] != null) params['mode'] = xh['mode'].toString();
    }

    if (security == 'tls' && stream['tlsSettings'] is Map) {
      final tls = stream['tlsSettings'] as Map;
      if (tls['serverName'] != null && tls['serverName'].toString().isNotEmpty) {
        params['sni'] = tls['serverName'].toString();
      }
      if (tls['settings'] is Map && (tls['settings'] as Map)['fingerprint'] != null) {
        params['fp'] = (tls['settings'] as Map)['fingerprint'].toString();
      }
    } else if (security == 'reality' && stream['realitySettings'] is Map) {
      final reality = stream['realitySettings'] as Map;
      final serverNames = reality['serverNames'];
      if (serverNames is List && serverNames.isNotEmpty) {
        params['sni'] = serverNames.first.toString();
      }
      final shortIds = reality['shortIds'];
      if (shortIds is List && shortIds.isNotEmpty) {
        params['sid'] = shortIds.first.toString();
      }
      if (reality['settings'] is Map) {
        final rs = reality['settings'] as Map;
        if (rs['publicKey'] != null) params['pbk'] = rs['publicKey'].toString();
        if (rs['fingerprint'] != null) params['fp'] = rs['fingerprint'].toString();
        if (rs['spiderX'] != null) params['spx'] = rs['spiderX'].toString();
      }
      params.putIfAbsent('fp', () => 'chrome');
    }

    final query = params.entries
        .where((e) => e.value.isNotEmpty)
        .map((e) => '${Uri.encodeQueryComponent(e.key)}=${Uri.encodeQueryComponent(e.value)}')
        .join('&');

    final scheme = inbound.protocol == 'trojan' ? 'trojan' : 'vless';
    return '$scheme://$clientSecret@$host:$port?$query#$encodedRemark';
  }

  Map<String, dynamic> _decodeResponse(dynamic raw) {
    if (raw is Map<String, dynamic>) return raw;
    if (raw is String && raw.isNotEmpty) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {}
    }
    return {};
  }
}
