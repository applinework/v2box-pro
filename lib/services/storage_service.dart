import 'dart:convert';

import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models/vpn_config.dart';

class StorageService {
  static const _kBackendUrlKey = 'v2box_backend_url';
  static const _kAuthTokenKey = 'v2box_auth_token';
  static const _kSessionRoleKey = 'v2box_session_role';
  static const _kManualConfigsKey = 'v2box_manual_configs';
  static const _kBypassIranKey = 'v2box_bypass_iran';
  static const _kDnsServerKey = 'v2box_dns_server';

  // Change this default to your VPS domain/IP before building, or edit in-app!
  static const String defaultBackendUrl = 'http://10.0.2.2:3000';

  final FlutterSecureStorage _secureStorage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  Future<String> loadBackendUrl() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kBackendUrlKey) ?? defaultBackendUrl;
  }

  Future<void> saveBackendUrl(String url) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kBackendUrlKey, url.trim());
  }

  Future<void> saveSession({required String role, required String token}) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kSessionRoleKey, role);
    await _secureStorage.write(key: _kAuthTokenKey, value: token);
  }

  Future<({String? role, String? token})> loadSession() async {
    final prefs = await SharedPreferences.getInstance();
    final role = prefs.getString(_kSessionRoleKey);
    final token = await _secureStorage.read(key: _kAuthTokenKey);
    return (role: role, token: token);
  }

  Future<void> clearSession() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(_kSessionRoleKey);
    await _secureStorage.delete(key: _kAuthTokenKey);
  }

  Future<List<VpnConfigItem>> loadManualConfigs() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_kManualConfigsKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final list = jsonDecode(raw) as List<dynamic>;
      return list
          .whereType<Map<String, dynamic>>()
          .map(VpnConfigItem.fromJson)
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> saveManualConfigs(List<VpnConfigItem> configs) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(
      _kManualConfigsKey,
      jsonEncode(configs.map((c) => c.toJson()).toList()),
    );
  }

  Future<bool> loadBypassIran() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getBool(_kBypassIranKey) ?? true;
  }

  Future<void> saveBypassIran(bool value) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_kBypassIranKey, value);
  }

  Future<String> loadDnsServer() async {
    final prefs = await SharedPreferences.getInstance();
    return prefs.getString(_kDnsServerKey) ?? '1.1.1.1';
  }

  Future<void> saveDnsServer(String dns) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_kDnsServerKey, dns);
  }
}
