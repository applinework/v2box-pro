class VpnConfigItem {
  final String id;
  final int inboundId;
  final String clientId; // UUID or password on 3x-ui
  final String clientEmail; // Unique email in 3x-ui
  final String remark;
  final String protocol;
  final String address;
  final int port;
  final String shareLink;
  final int? pingMs;
  final bool isManual;

  const VpnConfigItem({
    required this.id,
    required this.inboundId,
    required this.clientId,
    required this.clientEmail,
    required this.remark,
    required this.protocol,
    required this.address,
    required this.port,
    required this.shareLink,
    this.pingMs,
    this.isManual = false,
  });

  VpnConfigItem copyWith({
    int? pingMs,
    bool clearPing = false,
    String? remark,
    String? shareLink,
  }) {
    return VpnConfigItem(
      id: id,
      inboundId: inboundId,
      clientId: clientId,
      clientEmail: clientEmail,
      remark: remark ?? this.remark,
      protocol: protocol,
      address: address,
      port: port,
      shareLink: shareLink ?? this.shareLink,
      pingMs: clearPing ? null : (pingMs ?? this.pingMs),
      isManual: isManual,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'inboundId': inboundId,
        'clientId': clientId,
        'clientEmail': clientEmail,
        'remark': remark,
        'protocol': protocol,
        'address': address,
        'port': port,
        'shareLink': shareLink,
        'isManual': isManual,
      };

  factory VpnConfigItem.fromJson(Map<String, dynamic> json) {
    return VpnConfigItem(
      id: json['id'] as String,
      inboundId: (json['inboundId'] as num?)?.toInt() ?? 0,
      clientId: json['clientId'] as String? ?? '',
      clientEmail: json['clientEmail'] as String? ?? '',
      remark: json['remark'] as String? ?? 'Server',
      protocol: json['protocol'] as String? ?? 'vless',
      address: json['address'] as String? ?? '',
      port: (json['port'] as num?)?.toInt() ?? 443,
      shareLink: json['shareLink'] as String? ?? '',
      isManual: json['isManual'] as bool? ?? false,
    );
  }
}
