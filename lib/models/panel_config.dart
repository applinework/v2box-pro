class PanelConfig {
  final String baseUrl;
  final String webBasePath;
  final String username;
  final String password;
  final bool allowSelfSignedCert;
  final List<int> selectedInboundIds;
  final int defaultTrafficGb;
  final int defaultExpiryDays;
  final int defaultLimitIp;
  final bool isConnected;

  const PanelConfig({
    this.baseUrl = '',
    this.webBasePath = '',
    this.username = '',
    this.password = '',
    this.allowSelfSignedCert = true,
    this.selectedInboundIds = const [],
    this.defaultTrafficGb = 50,
    this.defaultExpiryDays = 30,
    this.defaultLimitIp = 2,
    this.isConnected = false,
  });

  String get normalizedBaseUrl {
    var url = baseUrl.trim();
    while (url.endsWith('/')) {
      url = url.substring(0, url.length - 1);
    }
    var path = webBasePath.trim();
    if (path.isNotEmpty) {
      if (!path.startsWith('/')) path = '/$path';
      while (path.endsWith('/')) {
        path = path.substring(0, path.length - 1);
      }
      return '$url$path';
    }
    return url;
  }

  String get serverHost {
    try {
      final uri = Uri.parse(baseUrl.trim());
      return uri.host;
    } catch (_) {
      return '';
    }
  }

  PanelConfig copyWith({
    String? baseUrl,
    String? webBasePath,
    String? username,
    String? password,
    bool? allowSelfSignedCert,
    List<int>? selectedInboundIds,
    int? defaultTrafficGb,
    int? defaultExpiryDays,
    int? defaultLimitIp,
    bool? isConnected,
  }) {
    return PanelConfig(
      baseUrl: baseUrl ?? this.baseUrl,
      webBasePath: webBasePath ?? this.webBasePath,
      username: username ?? this.username,
      password: password ?? this.password,
      allowSelfSignedCert: allowSelfSignedCert ?? this.allowSelfSignedCert,
      selectedInboundIds: selectedInboundIds ?? this.selectedInboundIds,
      defaultTrafficGb: defaultTrafficGb ?? this.defaultTrafficGb,
      defaultExpiryDays: defaultExpiryDays ?? this.defaultExpiryDays,
      defaultLimitIp: defaultLimitIp ?? this.defaultLimitIp,
      isConnected: isConnected ?? this.isConnected,
    );
  }

  Map<String, dynamic> toJson() => {
        'baseUrl': baseUrl,
        'webBasePath': webBasePath,
        'username': username,
        'password': password,
        'allowSelfSignedCert': allowSelfSignedCert,
        'selectedInboundIds': selectedInboundIds,
        'defaultTrafficGb': defaultTrafficGb,
        'defaultExpiryDays': defaultExpiryDays,
        'defaultLimitIp': defaultLimitIp,
        'isConnected': isConnected,
      };

  factory PanelConfig.fromJson(Map<String, dynamic> json) {
    return PanelConfig(
      baseUrl: json['baseUrl'] as String? ?? '',
      webBasePath: json['webBasePath'] as String? ?? '',
      username: json['username'] as String? ?? '',
      password: json['password'] as String? ?? '',
      allowSelfSignedCert: json['allowSelfSignedCert'] as bool? ?? true,
      selectedInboundIds: (json['selectedInboundIds'] as List<dynamic>?)
              ?.map((e) => (e as num).toInt())
              .toList() ??
          const [],
      defaultTrafficGb: (json['defaultTrafficGb'] as num?)?.toInt() ?? 50,
      defaultExpiryDays: (json['defaultExpiryDays'] as num?)?.toInt() ?? 30,
      defaultLimitIp: (json['defaultLimitIp'] as num?)?.toInt() ?? 2,
      isConnected: json['isConnected'] as bool? ?? false,
    );
  }
}
