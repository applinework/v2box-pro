import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';

class SettingsTab extends StatelessWidget {
  const SettingsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Column(
              children: [
                SwitchListTile(
                  value: state.bypassIran,
                  onChanged: (v) => state.setBypassIran(v),
                  title: const Text('دور زدن شبکه داخلی (LAN Bypass)'),
                  subtitle: const Text(
                    'ترافیک آی‌پی‌های محلی بدون عبور از VPN ارسال شود',
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                  activeColor: AppTheme.accent,
                ),
                const Divider(height: 1),
                ListTile(
                  leading: const Icon(Icons.dns_rounded, color: AppTheme.accentBlue),
                  title: const Text('سرور DNS'),
                  subtitle: Text(state.dnsServer),
                  trailing: DropdownButton<String>(
                    value: state.dnsServer,
                    underline: const SizedBox.shrink(),
                    items: const [
                      DropdownMenuItem(value: '1.1.1.1', child: Text('Cloudflare (1.1.1.1)')),
                      DropdownMenuItem(value: '8.8.8.8', child: Text('Google (8.8.8.8)')),
                      DropdownMenuItem(value: '9.9.9.9', child: Text('Quad9 (9.9.9.9)')),
                    ],
                    onChanged: (val) {
                      if (val != null) state.setDnsServer(val);
                    },
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.logout_rounded, color: AppTheme.danger),
              title: const Text(
                'خروج از حساب کاربری',
                style: TextStyle(color: AppTheme.danger, fontWeight: FontWeight.w700),
              ),
              onTap: () => state.logout(),
            ),
          ),
        ],
      ),
    );
  }
}
