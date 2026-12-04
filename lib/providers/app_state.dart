import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:uuid/uuid.dart';

import '../models/app_user.dart';
import '../models/inbound_model.dart';
import '../models/panel_config.dart';
import '../models/vpn_config.dart';
import '../services/backend_api_service.dart';
import '../services/storage_service.dart';
import '../services/vpn_service.dart';

enum SessionRole { none, user, admin }

class AppState extends ChangeNotifier {
  final StorageService _storage = StorageService();
  final BackendApiService _api = BackendApiService();
  final VpnCoreService _vpn = VpnCoreService();
  final Uuid _uuid = const Uuid();

  bool _isBootstrapped = false;
  bool get isBootstrapped => _isBootstrapped;

  String _backendUrl = StorageService.defaultBackendUrl;
  String get backendUrl => _backendUrl;

  String? _authToken;
  SessionRole _role = SessionRole.none;
  SessionRole get role => _role;

  AppUser? _currentUser;
  List<VpnConfigItem> _manualConfigs = [];

  PanelConfig _panelConfig = const PanelConfig();
  PanelConfig get panelConfig => _panelConfig;

  List<AppUser> _users = [];
  List<AppUser> get users => List.unmodifiable(_users);

  List<XuiInbound> _inbounds = [];
  List<XuiInbound> get inbounds => List.unmodifiable(_inbounds);

  List<ClientTraffic> _currentUserTraffics = [];
  List<ClientTraffic> get currentUserTraffics =>
      List.unmodifiable(_currentUserTraffics);

  String? _selectedConfigId;
  String? get selectedConfigId => _selectedConfigId;

  VpnRuntimeStatus _vpnStatus = const VpnRuntimeStatus();
  VpnRuntimeStatus get vpnStatus => _vpnStatus;

  bool _isBusy = false;
  bool get isBusy => _isBusy;

  bool _bypassIran = true;
  bool get bypassIran => _bypassIran;

  String _dnsServer = '1.1.1.1';
  String get dnsServer => _dnsServer;

  StreamSubscription<VpnRuntimeStatus>? _vpnSub;

  AppUser? get currentUser {
    if (_currentUser == null) return null;
    return _currentUser!.copyWith(
      configs: [..._currentUser!.configs, ..._manualConfigs],
    );
  }

  VpnConfigItem? get selectedConfig {
    final user = currentUser;
    if (user == null || user.configs.isEmpty) return null;
    if (_selectedConfigId != null) {
      for (final c in user.configs) {
        if (c.id == _selectedConfigId) return c;
      }
    }
    return user.configs.first;
  }

  Future<void> bootstrap() async {
    _backendUrl = await _storage.loadBackendUrl();
    _bypassIran = await _storage.loadBypassIran();
    _dnsServer = await _storage.loadDnsServer();
    _manualConfigs = await _storage.loadManualConfigs();

    final session = await _storage.loadSession();
    if (session.token != null && session.token!.isNotEmpty) {
      _authToken = session.token;
      if (session.role == 'admin') {
        _role = SessionRole.admin;
        unawaited(_refreshAdminData());
      } else if (session.role == 'user') {
        try {
          final res = await _api.fetchUserMe(
            baseUrl: _backendUrl,
            token: _authToken!,
          );
          _currentUser = res.user;
          _currentUserTraffics = res.traffics;
          _role = SessionRole.user;
        } catch (_) {
          await _storage.clearSession();
          _authToken = null;
          _role = SessionRole.none;
        }
      }
    }

    _vpnSub = _vpn.statusStream.listen((status) {
      _vpnStatus = status;
      notifyListeners();
    });

    _isBootstrapped = true;
    notifyListeners();
  }

  Future<bool> setBackendUrl(String url) async {
    _backendUrl = url.trim();
    await _storage.saveBackendUrl(_backendUrl);
    notifyListeners();
    return _api.checkHealth(_backendUrl);
  }

  // -------------------- AUTH --------------------

  Future<String?> registerUser({
    required String username,
    required String emailOrPhone,
    required String password,
  }) async {
    try {
      await _api.registerUser(
        baseUrl: _backendUrl,
        username: username,
        emailOrPhone: emailOrPhone,
        password: password,
      );
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> loginUser({
    required String username,
    required String password,
  }) async {
    try {
      final res = await _api.loginUser(
        baseUrl: _backendUrl,
        username: username,
        password: password,
      );
      _authToken = res.token;
      _currentUser = res.user;
      _role = SessionRole.user;
      if (res.user.configs.isNotEmpty) {
        _selectedConfigId = res.user.configs.first.id;
      }
      await _storage.saveSession(role: 'user', token: res.token);
      notifyListeners();
      unawaited(refreshCurrentUserTraffic());
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> loginAdmin({
    required String username,
    required String password,
  }) async {
    try {
      final res = await _api.loginAdmin(
        baseUrl: _backendUrl,
        username: username,
        password: password,
      );
      _authToken = res.token;
      _panelConfig = res.panelConfig;
      _role = SessionRole.admin;
      await _storage.saveSession(role: 'admin', token: res.token);
      notifyListeners();
      unawaited(_refreshAdminData());
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<void> logout() async {
    if (_vpnStatus.isConnected) {
      await _vpn.disconnect();
    }
    _role = SessionRole.none;
    _authToken = null;
    _currentUser = null;
    _selectedConfigId = null;
    _currentUserTraffics = [];
    _users = [];
    _inbounds = [];
    await _storage.clearSession();
    notifyListeners();
  }

  Future<String?> updateAdminPassword(
    String newUsername,
    String newPassword,
  ) async {
    if (_authToken == null) return 'نشست ادمین منقضی شده است.';
    try {
      await _api.updateAdminCredentials(
        baseUrl: _backendUrl,
        token: _authToken!,
        username: newUsername,
        password: newPassword,
      );
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  // -------------------- ADMIN 3X-UI VIA BACKEND --------------------

  Future<void> _refreshAdminData() async {
    if (_authToken == null) return;
    try {
      _panelConfig = await _api.getAdminPanel(
        baseUrl: _backendUrl,
        token: _authToken!,
      );
      _users = await _api.fetchAdminUsers(
        baseUrl: _backendUrl,
        token: _authToken!,
      );
      if (_panelConfig.isConnected) {
        final res = await _api.fetchAdminInbounds(
          baseUrl: _backendUrl,
          token: _authToken!,
        );
        _inbounds = res.inbounds;
      }
      notifyListeners();
    } catch (_) {}
  }

  Future<String?> refreshAdminUsers() async {
    if (_authToken == null) return 'نشست ادمین منقضی شده است.';
    _setBusy(true);
    try {
      _users = await _api.fetchAdminUsers(
        baseUrl: _backendUrl,
        token: _authToken!,
      );
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      _setBusy(false);
    }
  }

  Future<String?> connectAndSavePanel(PanelConfig newConfig) async {
    if (_authToken == null) return 'نشست ادمین منقضی شده است.';
    _setBusy(true);
    try {
      final res = await _api.connectAdminPanel(
        baseUrl: _backendUrl,
        token: _authToken!,
        config: newConfig,
      );
      _panelConfig = res.panelConfig;
      _inbounds = res.inbounds;
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      _setBusy(false);
    }
  }

  Future<String?> fetchPanelInbounds() async {
    if (_authToken == null) return 'نشست ادمین منقضی شده است.';
    _setBusy(true);
    try {
      final res = await _api.fetchAdminInbounds(
        baseUrl: _backendUrl,
        token: _authToken!,
      );
      _inbounds = res.inbounds;
      _panelConfig = _panelConfig.copyWith(
        selectedInboundIds: res.selectedInboundIds,
      );
      notifyListeners();
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      _setBusy(false);
    }
  }

  Future<void> toggleInboundSelection(int inboundId) async {
    if (_authToken == null) return;
    final current = List<int>.from(_panelConfig.selectedInboundIds);
    if (current.contains(inboundId)) {
      current.remove(inboundId);
    } else {
      current.add(inboundId);
    }
    _panelConfig = _panelConfig.copyWith(selectedInboundIds: current);
    notifyListeners();
    try {
      _panelConfig = await _api.updateSelectedInbounds(
        baseUrl: _backendUrl,
        token: _authToken!,
        selectedInboundIds: current,
      );
      notifyListeners();
    } catch (_) {}
  }

  Future<String?> approveAndProvisionUser({
    required String userId,
    required int trafficGb,
    required int expiryDays,
  }) async {
    if (_authToken == null) return 'نشست ادمین منقضی شده است.';
    _setBusy(true);
    try {
      final updated = await _api.approveUser(
        baseUrl: _backendUrl,
        token: _authToken!,
        userId: userId,
        trafficGb: trafficGb,
        expiryDays: expiryDays,
      );
      _replaceUserInList(updated);
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      _setBusy(false);
    }
  }

  Future<String?> rejectUser(String userId) async {
    if (_authToken == null) return 'نشست ادمین منقضی شده است.';
    try {
      final updated = await _api.rejectUser(
        baseUrl: _backendUrl,
        token: _authToken!,
        userId: userId,
      );
      _replaceUserInList(updated);
      return null;
    } catch (e) {
      return e.toString();
    }
  }

  Future<String?> revokeAndDisableUser(String userId) async {
    if (_authToken == null) return 'نشست ادمین منقضی شده است.';
    _setBusy(true);
    try {
      final updated = await _api.revokeUser(
        baseUrl: _backendUrl,
        token: _authToken!,
        userId: userId,
      );
      _replaceUserInList(updated);
      return null;
    } catch (e) {
      return e.toString();
    } finally {
      _setBusy(false);
    }
  }

  void _replaceUserInList(AppUser updated) {
    final idx = _users.indexWhere((u) => u.id == updated.id);
    if (idx != -1) {
      final next = List<AppUser>.from(_users);
      next[idx] = updated;
      _users = next;
      notifyListeners();
    }
  }

  // -------------------- USER VPN & CONFIGS --------------------

  void selectConfig(String configId) {
    _selectedConfigId = configId;
    notifyListeners();
  }

  Future<String?> toggleVpnConnection() async {
    if (_vpnStatus.isConnected) {
      await _vpn.disconnect();
      return null;
    }
    final config = selectedConfig;
    if (config == null) {
      return 'هیچ کانفیگی برای اتصال وجود ندارد.';
    }
    try {
      final ok = await _vpn.connect(
        shareLink: config.shareLink,
        remark: config.remark,
        bypassLanAndIran: _bypassIran,
      );
      if (!ok) return 'دسترسی VPN توسط سیستم تایید نشد.';
      return null;
    } catch (e) {
      return 'خطا در برقراری اتصال: $e';
    }
  }

  Future<void> pingAllConfigs() async {
    if (_currentUser == null) return;
    final serverConfigs = List<VpnConfigItem>.from(_currentUser!.configs);
    for (int i = 0; i < serverConfigs.length; i++) {
      final delay = await _vpn.testServerDelay(serverConfigs[i].shareLink);
      serverConfigs[i] = serverConfigs[i].copyWith(pingMs: delay);
      _currentUser = _currentUser!.copyWith(configs: serverConfigs);
      notifyListeners();
    }
    for (int i = 0; i < _manualConfigs.length; i++) {
      final delay = await _vpn.testServerDelay(_manualConfigs[i].shareLink);
      _manualConfigs[i] = _manualConfigs[i].copyWith(pingMs: delay);
      notifyListeners();
    }
  }

  Future<String?> importManualShareLink(String rawLink) async {
    final link = rawLink.trim();
    if (!link.startsWith('vless://') &&
        !link.startsWith('vmess://') &&
        !link.startsWith('trojan://') &&
        !link.startsWith('ss://')) {
      return 'لینک معتبر نیست (فقط vless / vmess / trojan / ss پشتیبانی می‌شود).';
    }

    final protocol = link.split('://').first;
    final uri = Uri.tryParse(link);
    final remark = (uri?.fragment.isNotEmpty ?? false)
        ? Uri.decodeComponent(uri!.fragment)
        : 'کانفیگ دستی (${protocol.toUpperCase()})';

    final newItem = VpnConfigItem(
      id: _uuid.v4(),
      inboundId: 0,
      clientId: '',
      clientEmail: '',
      remark: remark,
      protocol: protocol,
      address: uri?.host ?? 'custom',
      port: uri?.port ?? 443,
      shareLink: link,
      isManual: true,
    );

    _manualConfigs = [..._manualConfigs, newItem];
    await _storage.saveManualConfigs(_manualConfigs);
    _selectedConfigId ??= newItem.id;
    notifyListeners();
    return null;
  }

  Future<void> refreshCurrentUserTraffic() async {
    if (_authToken == null || _role != SessionRole.user) return;
    try {
      final res = await _api.fetchUserMe(
        baseUrl: _backendUrl,
        token: _authToken!,
      );
      _currentUser = res.user;
      _currentUserTraffics = res.traffics;
      notifyListeners();
    } catch (_) {}
  }

  Future<void> setBypassIran(bool value) async {
    _bypassIran = value;
    await _storage.saveBypassIran(value);
    notifyListeners();
  }

  Future<void> setDnsServer(String dns) async {
    _dnsServer = dns;
    await _storage.saveDnsServer(dns);
    notifyListeners();
  }

  void _setBusy(bool value) {
    _isBusy = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _vpnSub?.cancel();
    _vpn.dispose();
    super.dispose();
  }
}
