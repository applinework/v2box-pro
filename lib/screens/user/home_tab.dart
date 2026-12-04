import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';

class HomeTab extends StatelessWidget {
  const HomeTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final vpn = state.vpnStatus;
    final config = state.selectedConfig;
    final user = state.currentUser;
    final isConnected = vpn.isConnected;
    final isConnecting = vpn.isConnecting;

    final glowColor = isConnected
        ? AppTheme.accent
        : isConnecting
            ? AppTheme.warning
            : AppTheme.accentBlue;

    return Scaffold(
      appBar: AppBar(
        title: const Text('V2Box Pro'),
        actions: [
          if (user != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14),
              child: Chip(
                avatar: const Icon(Icons.person, size: 16, color: AppTheme.accent),
                label: Text(user.username, style: const TextStyle(fontSize: 12)),
                backgroundColor: AppTheme.surfaceAlt,
                side: BorderSide.none,
              ),
            ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
          child: Column(
            children: [
              // Status Pill
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
                decoration: BoxDecoration(
                  color: glowColor.withOpacity(0.12),
                  borderRadius: BorderRadius.circular(30),
                  border: Border.all(color: glowColor.withOpacity(0.45)),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Container(
                      width: 9,
                      height: 9,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: glowColor,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      isConnected
                          ? 'متصل شد • ${vpn.duration}'
                          : isConnecting
                              ? 'در حال اتصال...'
                              : 'متصل نیست',
                      style: TextStyle(
                        color: glowColor,
                        fontWeight: FontWeight.w700,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ),
              ),

              const Spacer(),

              // V2Box Style Power Button
              GestureDetector(
                onTap: () async {
                  final err = await context.read<AppState>().toggleVpnConnection();
                  if (err != null && context.mounted) {
                    ScaffoldMessenger.of(context).showSnackBar(
                      SnackBar(
                        content: Text(err),
                        backgroundColor: AppTheme.danger,
                      ),
                    );
                  }
                },
                child: AnimatedContainer(
                  duration: const Duration(milliseconds: 300),
                  width: 196,
                  height: 196,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppTheme.surface,
                    border: Border.all(
                      color: glowColor.withOpacity(isConnected ? 0.9 : 0.35),
                      width: 3,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: glowColor.withOpacity(isConnected ? 0.35 : 0.12),
                        blurRadius: isConnected ? 42 : 20,
                        spreadRadius: isConnected ? 6 : 1,
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.power_settings_new_rounded,
                        size: 68,
                        color: glowColor,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        isConnected ? 'قطع اتصال' : 'اتصال',
                        style: TextStyle(
                          fontSize: 17,
                          fontWeight: FontWeight.w800,
                          color: glowColor,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              const Spacer(),

              // Live Speed & Traffic Row
              Row(
                children: [
                  Expanded(
                    child: _StatCard(
                      icon: Icons.arrow_downward_rounded,
                      color: AppTheme.accent,
                      label: 'دانلود',
                      speed: '${formatBytes(vpn.downloadSpeed)}/s',
                      total: formatBytes(vpn.downloadTotal),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: _StatCard(
                      icon: Icons.arrow_upward_rounded,
                      color: AppTheme.accentBlue,
                      label: 'آپلود',
                      speed: '${formatBytes(vpn.uploadSpeed)}/s',
                      total: formatBytes(vpn.uploadTotal),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 14),

              // Active Selected Server Card
              Card(
                child: ListTile(
                  contentPadding:
                      const EdgeInsets.symmetric(horizontal: 16, vertical: 6),
                  leading: Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: AppTheme.accent.withOpacity(0.14),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.public_rounded,
                      color: AppTheme.accent,
                    ),
                  ),
                  title: Text(
                    config?.remark ?? 'کانفیگی انتخاب نشده است',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700),
                  ),
                  subtitle: Text(
                    config != null
                        ? '${config.protocol.toUpperCase()} • ${config.address}:${config.port}'
                        : 'از تب کانفیگ‌ها یک سرور انتخاب کنید',
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  trailing: config?.pingMs != null
                      ? Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 4,
                          ),
                          decoration: BoxDecoration(
                            color: (config!.pingMs! > 0
                                    ? AppTheme.accent
                                    : AppTheme.danger)
                                .withOpacity(0.14),
                            borderRadius: BorderRadius.circular(8),
                          ),
                          child: Text(
                            config.pingMs! > 0 ? '${config.pingMs} ms' : 'Timeout',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w700,
                              color: config.pingMs! > 0
                                  ? AppTheme.accent
                                  : AppTheme.danger,
                            ),
                          ),
                        )
                      : const Icon(Icons.chevron_left_rounded),
                ),
              ),
              const SizedBox(height: 8),
            ],
          ),
        ),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String label;
  final String speed;
  final String total;

  const _StatCard({
    required this.icon,
    required this.color,
    required this.label,
    required this.speed,
    required this.total,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, size: 16, color: color),
                const SizedBox(width: 6),
                Text(
                  label,
                  style: const TextStyle(
                    color: AppTheme.textSecondary,
                    fontSize: 12,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              speed,
              textDirection: TextDirection.ltr,
              style: const TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              'مجموع: $total',
              style: const TextStyle(
                color: AppTheme.textSecondary,
                fontSize: 11,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
