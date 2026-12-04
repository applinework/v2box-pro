import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:provider/provider.dart';
import 'package:qr_flutter/qr_flutter.dart';

import '../../models/vpn_config.dart';
import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';

class ConfigsTab extends StatefulWidget {
  const ConfigsTab({super.key});

  @override
  State<ConfigsTab> createState() => _ConfigsTabState();
}

class _ConfigsTabState extends State<ConfigsTab> {
  bool _pinging = false;

  Future<void> _pingAll() async {
    setState(() => _pinging = true);
    await context.read<AppState>().pingAllConfigs();
    if (mounted) setState(() => _pinging = false);
  }

  Future<void> _importFromClipboard() async {
    final data = await Clipboard.getData(Clipboard.kTextPlain);
    final text = data?.text ?? '';
    if (text.trim().isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('کلیپ‌بورد خالی است.')),
      );
      return;
    }
    if (!mounted) return;
    final err = await context.read<AppState>().importManualShareLink(text);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? 'کانفیگ با موفقیت اضافه شد.'),
        backgroundColor: err != null ? AppTheme.danger : AppTheme.accent,
      ),
    );
  }

  void _showQrDialog(VpnConfigItem item) {
    showDialog(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text(item.remark, style: const TextStyle(fontSize: 16)),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(14),
              ),
              child: QrImageView(
                data: item.shareLink,
                size: 210,
                backgroundColor: Colors.white,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '${item.protocol.toUpperCase()} • ${item.address}:${item.port}',
              textDirection: TextDirection.ltr,
              style: const TextStyle(color: AppTheme.textSecondary, fontSize: 12),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () {
              Clipboard.setData(ClipboardData(text: item.shareLink));
              Navigator.pop(context);
              ScaffoldMessenger.of(context).showSnackBar(
                const SnackBar(content: Text('لینک کانفیگ کپی شد.')),
              );
            },
            child: const Text('کپی لینک'),
          ),
          TextButton(
            onPressed: () => Navigator.pop(context),
            child: const Text('بستن'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final configs = state.currentUser?.configs ?? [];
    final selectedId = state.selectedConfig?.id;

    return Scaffold(
      appBar: AppBar(
        title: const Text('کانفیگ‌های اختصاصی'),
        actions: [
          IconButton(
            tooltip: 'تست پینگ همه',
            onPressed: _pinging ? null : _pingAll,
            icon: _pinging
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Icon(Icons.speed_rounded),
          ),
          IconButton(
            tooltip: 'افزودن از کلیپ‌بورد',
            onPressed: _importFromClipboard,
            icon: const Icon(Icons.add_link_rounded),
          ),
        ],
      ),
      body: configs.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.dns_outlined, size: 56, color: AppTheme.textSecondary),
                    SizedBox(height: 14),
                    Text(
                      'هنوز کانفیگی برای شما ثبت نشده است',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'پس از تایید ادمین، اینباندهای اختصاصی شما به‌صورت خودکار اینجا نمایش داده می‌شوند.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            )
          : ListView.separated(
              padding: const EdgeInsets.all(16),
              itemCount: configs.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (context, index) {
                final item = configs[index];
                final isSelected = item.id == selectedId;
                return Card(
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(16),
                    side: BorderSide(
                      color: isSelected
                          ? AppTheme.accent
                          : Colors.white.withOpacity(0.06),
                      width: isSelected ? 1.5 : 1,
                    ),
                  ),
                  child: ListTile(
                    onTap: () => state.selectConfig(item.id),
                    contentPadding:
                        const EdgeInsets.symmetric(horizontal: 14, vertical: 6),
                    leading: Container(
                      width: 46,
                      height: 46,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: (isSelected ? AppTheme.accent : AppTheme.accentBlue)
                            .withOpacity(0.15),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        item.protocol.toUpperCase().substring(0, item.protocol.length > 4 ? 4 : item.protocol.length),
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w800,
                          color: isSelected ? AppTheme.accent : AppTheme.accentBlue,
                        ),
                      ),
                    ),
                    title: Text(
                      item.remark,
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      '${item.address}:${item.port}${item.isManual ? " • دستی" : " • اختصاصی 3x-ui"}',
                      textDirection: TextDirection.ltr,
                      style: const TextStyle(
                        color: AppTheme.textSecondary,
                        fontSize: 12,
                      ),
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        if (item.pingMs != null)
                          Padding(
                            padding: const EdgeInsets.only(left: 8),
                            child: Text(
                              item.pingMs! > 0 ? '${item.pingMs}ms' : 'ERR',
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: item.pingMs! > 0
                                    ? AppTheme.accent
                                    : AppTheme.danger,
                              ),
                            ),
                          ),
                        IconButton(
                          icon: const Icon(Icons.qr_code_rounded, size: 20),
                          onPressed: () => _showQrDialog(item),
                        ),
                        IconButton(
                          icon: const Icon(Icons.copy_rounded, size: 20),
                          onPressed: () {
                            Clipboard.setData(ClipboardData(text: item.shareLink));
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(content: Text('لینک کانفیگ کپی شد.')),
                            );
                          },
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
    );
  }
}
