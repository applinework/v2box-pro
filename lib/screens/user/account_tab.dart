import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';

class AccountTab extends StatelessWidget {
  const AccountTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final user = state.currentUser;
    final traffics = state.currentUserTraffics;

    final totalUp = traffics.fold<int>(0, (sum, t) => sum + t.up);
    final totalDown = traffics.fold<int>(0, (sum, t) => sum + t.down);
    final usedBytes = totalUp + totalDown;
    final limitBytes = (user?.trafficLimitGb ?? 0) * 1024 * 1024 * 1024;
    final progress = limitBytes > 0 ? (usedBytes / limitBytes).clamp(0.0, 1.0) : 0.0;

    String expiryLabel = 'نامحدود';
    if (user != null && user.expiryTimestampMs > 0) {
      final expiry = DateTime.fromMillisecondsSinceEpoch(user.expiryTimestampMs);
      final diff = expiry.difference(DateTime.now()).inDays;
      expiryLabel = diff >= 0 ? '$diff روز باقی‌مانده' : 'منقضی شده';
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('وضعیت اشتراک و ترافیک'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی از سرور',
            onPressed: () => state.refreshCurrentUserTraffic(),
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(20),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      const CircleAvatar(
                        radius: 26,
                        backgroundColor: AppTheme.surfaceAlt,
                        child: Icon(Icons.person_rounded, color: AppTheme.accent),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              user?.username ?? '-',
                              style: const TextStyle(
                                fontSize: 18,
                                fontWeight: FontWeight.w800,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              'شناسه اشتراک: ${user?.subId ?? '-'}',
                              style: const TextStyle(
                                color: AppTheme.textSecondary,
                                fontSize: 12,
                              ),
                            ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: AppTheme.accent.withOpacity(0.15),
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: const Text(
                          'فعال',
                          style: TextStyle(
                            color: AppTheme.accent,
                            fontWeight: FontWeight.w700,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 22),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'مصرف ترافیک',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                      Text(
                        limitBytes > 0
                            ? '${formatBytes(usedBytes)} / ${user?.trafficLimitGb} GB'
                            : '${formatBytes(usedBytes)} / نامحدود',
                        textDirection: TextDirection.ltr,
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(10),
                    child: LinearProgressIndicator(
                      value: progress,
                      minHeight: 10,
                      backgroundColor: AppTheme.surfaceAlt,
                      color: progress > 0.85 ? AppTheme.danger : AppTheme.accent,
                    ),
                  ),
                  const SizedBox(height: 18),
                  Row(
                    children: [
                      Expanded(
                        child: _MiniInfo(
                          label: 'اعتبار زمانی',
                          value: expiryLabel,
                          icon: Icons.timer_outlined,
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: _MiniInfo(
                          label: 'اینباندهای فعال',
                          value: '${user?.configs.length ?? 0} سرور',
                          icon: Icons.dns_outlined,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (traffics.isNotEmpty) ...[
            const Padding(
              padding: EdgeInsets.symmetric(horizontal: 4, vertical: 8),
              child: Text(
                'جزئیات مصرف به تفکیک اینباند',
                style: TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
              ),
            ),
            ...traffics.map(
              (t) => Card(
                child: ListTile(
                  title: Text(
                    t.email,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                  ),
                  subtitle: Text(
                    'دانلود: ${formatBytes(t.down)} • آپلود: ${formatBytes(t.up)}',
                    style: const TextStyle(
                      color: AppTheme.textSecondary,
                      fontSize: 12,
                    ),
                  ),
                  trailing: Icon(
                    t.enable ? Icons.check_circle : Icons.cancel,
                    color: t.enable ? AppTheme.accent : AppTheme.danger,
                    size: 20,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class _MiniInfo extends StatelessWidget {
  final String label;
  final String value;
  final IconData icon;

  const _MiniInfo({
    required this.label,
    required this.value,
    required this.icon,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppTheme.surfaceAlt,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.accentBlue),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontSize: 11,
                    color: AppTheme.textSecondary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  value,
                  style: const TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
