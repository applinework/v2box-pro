import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';

class InboundsTab extends StatelessWidget {
  const InboundsTab({super.key});

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final inbounds = state.inbounds;
    final selectedIds = state.panelConfig.selectedInboundIds;

    return Scaffold(
      appBar: AppBar(
        title: const Text('اینباندهای پنل 3x-ui'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی لیست اینباندها',
            onPressed: state.isBusy
                ? null
                : () async {
                    final err = await state.fetchPanelInbounds();
                    if (err != null && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(err),
                          backgroundColor: AppTheme.danger,
                        ),
                      );
                    }
                  },
            icon: const Icon(Icons.refresh_rounded),
          ),
        ],
      ),
      body: inbounds.isEmpty
          ? const Center(
              child: Padding(
                padding: EdgeInsets.all(32),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(Icons.layers_clear_outlined,
                        size: 56, color: AppTheme.textSecondary),
                    SizedBox(height: 14),
                    Text(
                      'اینباندی دریافت نشده است',
                      style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                    ),
                    SizedBox(height: 6),
                    Text(
                      'ابتدا در تب «پنل 3x-ui» به سرور خود متصل شوید تا اینباندها به‌صورت خودکار بارگذاری شوند.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  ],
                ),
              ),
            )
          : Column(
              children: [
                Container(
                  width: double.infinity,
                  margin: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: AppTheme.surfaceAlt,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Text(
                    'اینباندهای تیک‌خورده هنگام تایید هر کاربر، به‌صورت خودکار با UUID و اکانت اختصاصی روی سرور 3x-ui ساخته و به حساب همان کاربر اضافه می‌شوند.',
                    style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
                  ),
                ),
                Expanded(
                  child: ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: inbounds.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final inbound = inbounds[index];
                      final isChecked = selectedIds.contains(inbound.id);
                      final supported = inbound.enable && inbound.isSupportedProtocol;

                      return Card(
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(16),
                          side: BorderSide(
                            color: isChecked
                                ? AppTheme.accent.withOpacity(0.6)
                                : Colors.white.withOpacity(0.06),
                          ),
                        ),
                        child: CheckboxListTile(
                          value: isChecked,
                          activeColor: AppTheme.accent,
                          checkColor: Colors.black,
                          onChanged: supported
                              ? (_) => state.toggleInboundSelection(inbound.id)
                              : null,
                          title: Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 8,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: AppTheme.accentBlue.withOpacity(0.16),
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  inbound.protocol.toUpperCase(),
                                  style: const TextStyle(
                                    fontSize: 11,
                                    fontWeight: FontWeight.w800,
                                    color: AppTheme.accentBlue,
                                  ),
                                ),
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  inbound.remark,
                                  style: const TextStyle(fontWeight: FontWeight.w700),
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ],
                          ),
                          subtitle: Padding(
                            padding: const EdgeInsets.only(top: 6),
                            child: Text(
                              'پورت: ${inbound.port} • ${inbound.network.toUpperCase()} / ${inbound.security.toUpperCase()} • ${inbound.clientCount} کلاینت',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.textSecondary,
                              ),
                            ),
                          ),
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
    );
  }
}
