import 'dart:async';

import 'package:flutter_v2ray/flutter_v2ray.dart';

class VpnRuntimeStatus {
  final String state; // CONNECTED, DISCONNECTED, CONNECTING
  final String duration;
  final int uploadSpeed;
  final int downloadSpeed;
  final int uploadTotal;
  final int downloadTotal;

  const VpnRuntimeStatus({
    this.state = 'DISCONNECTED',
    this.duration = '00:00:00',
    this.uploadSpeed = 0,
    this.downloadSpeed = 0,
    this.uploadTotal = 0,
    this.downloadTotal = 0,
  });

  bool get isConnected => state.toUpperCase() == 'CONNECTED';
  bool get isConnecting => state.toUpperCase() == 'CONNECTING';
}

class VpnCoreService {
  late final FlutterV2ray _v2ray;
  bool _initialized = false;

  final StreamController<VpnRuntimeStatus> _statusController =
      StreamController<VpnRuntimeStatus>.broadcast();

  Stream<VpnRuntimeStatus> get statusStream => _statusController.stream;
  VpnRuntimeStatus _latest = const VpnRuntimeStatus();
  VpnRuntimeStatus get latestStatus => _latest;

  VpnCoreService() {
    _v2ray = FlutterV2ray(
      onStatusChanged: (V2RayStatus status) {
        _latest = VpnRuntimeStatus(
          state: status.state,
          duration: status.duration,
          uploadSpeed: status.uploadSpeed,
          downloadSpeed: status.downloadSpeed,
          uploadTotal: status.upload,
          downloadTotal: status.download,
        );
        _statusController.add(_latest);
      },
    );
  }

  Future<void> initialize() async {
    if (_initialized) return;
    await _v2ray.initializeV2Ray(
      notificationIconResourceType: 'mipmap',
      notificationIconResourceName: 'ic_launcher',
    );
    _initialized = true;
  }

  Future<bool> connect({
    required String shareLink,
    required String remark,
    bool bypassLanAndIran = true,
  }) async {
    await initialize();
    final granted = await _v2ray.requestPermission();
    if (!granted) return false;

    final parsed = FlutterV2ray.parseFromURL(shareLink);
    final bypassSubnets = bypassLanAndIran
        ? <String>[
            '10.0.0.0/8',
            '172.16.0.0/12',
            '192.168.0.0/16',
            '127.0.0.0/8',
          ]
        : null;

    await _v2ray.startV2Ray(
      remark: remark,
      config: parsed.getFullConfiguration(),
      bypassSubnets: bypassSubnets,
      proxyOnly: false,
      notificationDisconnectButtonName: 'قطع اتصال',
    );
    return true;
  }

  Future<void> disconnect() async {
    await initialize();
    await _v2ray.stopV2Ray();
  }

  Future<int> testServerDelay(String shareLink) async {
    try {
      await initialize();
      final parsed = FlutterV2ray.parseFromURL(shareLink);
      final delay = await _v2ray.getServerDelay(
        config: parsed.getFullConfiguration(),
      );
      return delay;
    } catch (_) {
      return -1;
    }
  }

  Future<String> getCoreVersion() async {
    try {
      await initialize();
      return await _v2ray.getCoreVersion();
    } catch (_) {
      return 'Xray-core';
    }
  }

  void dispose() {
    _statusController.close();
  }
}
