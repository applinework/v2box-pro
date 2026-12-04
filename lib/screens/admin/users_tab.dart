import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../models/app_user.dart';
import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';

class UsersTab extends StatefulWidget {
  const UsersTab({super.key});

  @override
  State<UsersTab> createState() => _UsersTabState();
}

class _UsersTabState extends State<UsersTab> {
  String _filter = 'pending'; // pending, approved, all

  Future<void> _showApproveDialog(AppUser user) async {
    final state = context.read<AppState>();
    final gbCtrl = TextEditingController(
      text: state.panelConfig.defaultTrafficGb.toString(),
    );
    final daysCtrl = TextEditingController(
      text: state.panelConfig.defaultExpiryDays.toString(),
    );

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: Text('تایید و ساخت خودکار برای ${user.username}'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'روی ${state.panelConfig.selectedInboundIds.length} اینباند انتخاب‌شده، کلاینت اختصاصی ساخته می‌شود:',
              style: const TextStyle(fontSize: 13, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 14),
            TextField(
              controller: gbCtrl,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'حجم اختصاصی (گیگابایت - ۰ برای نامحدود)',
              ),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: daysCtrl,
              keyboardType: TextInputType.number,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                labelText: 'مدت اعتبار (روز - ۰ برای نامحدود)',
              ),
            ),
          ],
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('انصراف'),
          ),
          ElevatedButton(
            style: ElevatedButton.styleFrom(minimumSize: const Size(120, 42)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('تایید و ساخت روی سرور'),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    final gb = int.tryParse(gbCtrl.text.trim()) ?? state.panelConfig.defaultTrafficGb;
    final days =
        int.tryParse(daysCtrl.text.trim()) ?? state.panelConfig.defaultExpiryDays;

    final err = await state.approveAndProvisionUser(
      userId: user.id,
      trafficGb: gb,
      expiryDays: days,
    );
    if (!mounted) return;

    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err ??
              'کاربر ${user.username} تایید شد و اینباندهای اختصاصی روی سرور 3x-ui ساخته شدند!',
        ),
        backgroundColor: err != null ? AppTheme.danger : AppTheme.accent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final filtered = state.users.where((u) {
      if (_filter == 'pending') return u.status == UserStatus.pending;
      if (_filter == 'approved') return u.status == UserStatus.approved;
      return true;
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: const Text('مدیریت کاربران'),
        actions: [
          IconButton(
            tooltip: 'به‌روزرسانی لیست کاربران',
            onPressed: state.isBusy
                ? null
                : () async {
                    final err = await state.refreshAdminUsers();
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
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
            child: SegmentedButton<String>(
              segments: const [
                ButtonSegment(value: 'pending', label: Text('در انتظار تایید')),
                ButtonSegment(value: 'approved', label: Text('تایید شده')),
                ButtonSegment(value: 'all', label: Text('همه')),
              ],
              selected: {_filter},
              onSelectionChanged: (s) => setState(() => _filter = s.first),
            ),
          ),
          Expanded(
            child: filtered.isEmpty
                ? const Center(
                    child: Text(
                      'کاربری در این بخش وجود ندارد.',
                      style: TextStyle(color: AppTheme.textSecondary),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(16),
                    itemCount: filtered.length,
                    separatorBuilder: (_, __) => const SizedBox(height: 10),
                    itemBuilder: (context, index) {
                      final user = filtered[index];
                      return _UserAdminCard(
                        user: user,
                        busy: state.isBusy,
                        onApprove: () => _showApproveDialog(user),
                        onReject: () => state.rejectUser(user.id),
                        onRevoke: () async {
                          final err = await state.revokeAndDisableUser(user.id);
                          if (!context.mounted) return;
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text(
                                err ?? 'اکانت کاربر از سرور 3x-ui حذف و غیرفعال شد.',
                              ),
                              backgroundColor:
                                  err != null ? AppTheme.danger : AppTheme.warning,
                            ),
                          );
                        },
                      );
                    },
                  ),
          ),
        ],
      ),
    );
  }
}

class _UserAdminCard extends StatelessWidget {
  final AppUser user;
  final bool busy;
  final VoidCallback onApprove;
  final VoidCallback onReject;
  final VoidCallback onRevoke;

  const _UserAdminCard({
    required this.user,
    required this.busy,
    required this.onApprove,
    required this.onReject,
    required this.onRevoke,
  });

  @override
  Widget build(BuildContext context) {
    final (label, color) = switch (user.status) {
      UserStatus.pending => ('در انتظار تایید', AppTheme.warning),
      UserStatus.approved => ('فعال (${user.configs.length} اینباند)', AppTheme.accent),
      UserStatus.rejected => ('رد شده', AppTheme.danger),
      UserStatus.disabled => ('غیرفعال', AppTheme.textSecondary),
    };

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: color.withOpacity(0.16),
                  child: Icon(Icons.person_rounded, color: color),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        user.username,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      if (user.emailOrPhone.isNotEmpty)
                        Text(
                          user.emailOrPhone,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding:
                      const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: color.withOpacity(0.15),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    label,
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      color: color,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            if (user.status == UserStatus.pending)
              Row(
                children: [
                  Expanded(
                    child: ElevatedButton.icon(
                      style: ElevatedButton.styleFrom(
                        minimumSize: const Size.fromHeight(44),
                      ),
                      onPressed: busy ? null : onApprove,
                      icon: const Icon(Icons.check_circle_outline, size: 18),
                      label: const Text('تایید و ساخت روی سرور'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppTheme.danger,
                      side: const BorderSide(color: AppTheme.danger),
                      minimumSize: const Size(80, 44),
                    ),
                    onPressed: busy ? null : onReject,
                    child: const Text('رد'),
                  ),
                ],
              ),
            if (user.status == UserStatus.approved)
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'حجم: ${user.trafficLimitGb == 0 ? "نامحدود" : "${user.trafficLimitGb} GB"}',
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.textSecondary,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: busy ? null : onRevoke,
                    icon: const Icon(Icons.delete_outline,
                        color: AppTheme.danger, size: 18),
                    label: const Text(
                      'حذف از 3x-ui و غیرفعال‌سازی',
                      style: TextStyle(color: AppTheme.danger, fontSize: 12),
                    ),
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }
}
