import 'dart:convert';

class XuiInbound {
  final int id;
  final int up;
  final int down;
  final int total;
  final String remark;
  final bool enable;
  final int expiryTime;
  final String listen;
  final int port;
  final String protocol;
  final String tag;
  final Map<String, dynamic> settings;
  final Map<String, dynamic> streamSettings;
  final List<Map<String, dynamic>> clientStats;

  const XuiInbound({
    required this.id,
    required this.up,
    required this.down,
    required this.total,
    required this.remark,
    required this.enable,
    required this.expiryTime,
    required this.listen,
    required this.port,
    required this.protocol,
    required this.tag,
    required this.settings,
    required this.streamSettings,
    required this.clientStats,
  });

  String get network => (streamSettings['network'] as String?) ?? 'tcp';
  String get security => (streamSettings['security'] as String?) ?? 'none';

  int get clientCount {
    final clients = settings['clients'];
    if (clients is List) return clients.length;
    return clientStats.length;
  }

  bool get isSupportedProtocol {
    final p = protocol.toLowerCase();
    return p == 'vless' || p == 'vmess' || p == 'trojan' || p == 'shadowsocks';
  }

  factory XuiInbound.fromJson(Map<String, dynamic> json) {
    Map<String, dynamic> parseNestedMap(dynamic raw) {
      if (raw is Map<String, dynamic>) return raw;
      if (raw is String && raw.trim().isNotEmpty) {
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) return decoded;
        } catch (_) {}
      }
      return {};
    }

    final rawStats = json['clientStats'];
    final stats = <Map<String, dynamic>>[];
    if (rawStats is List) {
      for (final item in rawStats) {
        if (item is Map<String, dynamic>) {
          stats.add(item);
        }
      }
    }

    return XuiInbound(
      id: (json['id'] as num?)?.toInt() ?? 0,
      up: (json['up'] as num?)?.toInt() ?? 0,
      down: (json['down'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      remark: json['remark'] as String? ?? 'Inbound #${json['id']}',
      enable: json['enable'] as bool? ?? true,
      expiryTime: (json['expiryTime'] as num?)?.toInt() ?? 0,
      listen: json['listen'] as String? ?? '',
      port: (json['port'] as num?)?.toInt() ?? 443,
      protocol: (json['protocol'] as String? ?? 'vless').toLowerCase(),
      tag: json['tag'] as String? ?? '',
      settings: parseNestedMap(json['settings']),
      streamSettings: parseNestedMap(json['streamSettings']),
      clientStats: stats,
    );
  }
}

class ClientTraffic {
  final String email;
  final bool enable;
  final int up;
  final int down;
  final int total;
  final int expiryTime;

  const ClientTraffic({
    required this.email,
    required this.enable,
    required this.up,
    required this.down,
    required this.total,
    required this.expiryTime,
  });

  int get used => up + down;
  int get remaining => total > 0 ? (total - used).clamp(0, total) : 0;

  factory ClientTraffic.fromJson(Map<String, dynamic> json) {
    return ClientTraffic(
      email: json['email'] as String? ?? '',
      enable: json['enable'] as bool? ?? true,
      up: (json['up'] as num?)?.toInt() ?? 0,
      down: (json['down'] as num?)?.toInt() ?? 0,
      total: (json['total'] as num?)?.toInt() ?? 0,
      expiryTime: (json['expiryTime'] as num?)?.toInt() ?? 0,
    );
  }
}
