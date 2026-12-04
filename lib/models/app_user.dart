import 'vpn_config.dart';

enum UserStatus { pending, approved, rejected, disabled }

class AppUser {
  final String id;
  final String username;
  final String emailOrPhone;
  final String passwordHash;
  final UserStatus status;
  final DateTime createdAt;
  final DateTime? approvedAt;
  final String subId;
  final int trafficLimitGb;
  final int expiryTimestampMs;
  final List<VpnConfigItem> configs;

  const AppUser({
    required this.id,
    required this.username,
    required this.emailOrPhone,
    required this.passwordHash,
    required this.status,
    required this.createdAt,
    this.approvedAt,
    required this.subId,
    this.trafficLimitGb = 50,
    this.expiryTimestampMs = 0,
    this.configs = const [],
  });

  AppUser copyWith({
    UserStatus? status,
    DateTime? approvedAt,
    int? trafficLimitGb,
    int? expiryTimestampMs,
    List<VpnConfigItem>? configs,
  }) {
    return AppUser(
      id: id,
      username: username,
      emailOrPhone: emailOrPhone,
      passwordHash: passwordHash,
      status: status ?? this.status,
      createdAt: createdAt,
      approvedAt: approvedAt ?? this.approvedAt,
      subId: subId,
      trafficLimitGb: trafficLimitGb ?? this.trafficLimitGb,
      expiryTimestampMs: expiryTimestampMs ?? this.expiryTimestampMs,
      configs: configs ?? this.configs,
    );
  }

  Map<String, dynamic> toJson() => {
        'id': id,
        'username': username,
        'emailOrPhone': emailOrPhone,
        'passwordHash': passwordHash,
        'status': status.name,
        'createdAt': createdAt.toIso8601String(),
        'approvedAt': approvedAt?.toIso8601String(),
        'subId': subId,
        'trafficLimitGb': trafficLimitGb,
        'expiryTimestampMs': expiryTimestampMs,
        'configs': configs.map((c) => c.toJson()).toList(),
      };

  factory AppUser.fromJson(Map<String, dynamic> json) {
    final statusName = json['status'] as String? ?? 'pending';
    final status = UserStatus.values.firstWhere(
      (s) => s.name == statusName,
      orElse: () => UserStatus.pending,
    );
    return AppUser(
      id: json['id'] as String? ?? '',
      username: json['username'] as String? ?? '',
      emailOrPhone: json['emailOrPhone'] as String? ?? '',
      passwordHash: json['passwordHash'] as String? ?? '',
      status: status,
      createdAt: DateTime.tryParse(json['createdAt'] as String? ?? '') ??
          DateTime.now(),
      approvedAt: json['approvedAt'] != null
          ? DateTime.tryParse(json['approvedAt'] as String)
          : null,
      subId: json['subId'] as String? ?? '',
      trafficLimitGb: (json['trafficLimitGb'] as num?)?.toInt() ?? 50,
      expiryTimestampMs: (json['expiryTimestampMs'] as num?)?.toInt() ?? 0,
      configs: (json['configs'] as List<dynamic>?)
              ?.map((e) => VpnConfigItem.fromJson(e as Map<String, dynamic>))
              .toList() ??
          const [],
    );
  }
}
