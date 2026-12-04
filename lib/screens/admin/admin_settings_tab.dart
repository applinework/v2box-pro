import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';

class AdminSettingsTab extends StatefulWidget {
  const AdminSettingsTab({super.key});

  @override
  State<AdminSettingsTab> createState() => _AdminSettingsTabState();
}

class _AdminSettingsTabState extends State<AdminSettingsTab> {
  final _newUserCtrl = TextEditingController(text: 'admin');
  final _newPassCtrl = TextEditingController();

  @override
  void dispose() {
    _newUserCtrl.dispose();
    _newPassCtrl.dispose();
    super.dispose();
  }

  Future<void> _saveAdminCreds() async {
    if (_newUserCtrl.text.trim().isEmpty || _newPassCtrl.text.length < 4) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('نام کاربری معتبر و رمز عبور حداقل ۴ کاراکتری وارد کنید.'),
          backgroundColor: AppTheme.danger,
        ),
      );
      return;
    }
    final err = await context.read<AppState>().updateAdminPassword(
          _newUserCtrl.text.trim(),
          _newPassCtrl.text,
        );
    _newPassCtrl.clear();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(err ?? 'اطلاعات ورود ادمین با موفقیت تغییر یافت.'),
        backgroundColor: err != null ? AppTheme.danger : AppTheme.accent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();

    return Scaffold(
      appBar: AppBar(title: const Text('تنظیمات ادمین')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'تغییر رمز ورود پنل مدیریت اپلیکیشن',
                    style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _newUserCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'نام کاربری جدید ادمین',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _newPassCtrl,
                    obscureText: true,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'رمز عبور جدید ادمین',
                    ),
                  ),
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: _saveAdminCreds,
                    child: const Text('ذخیره اطلاعات ادمین'),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 16),
          Card(
            child: ListTile(
              leading: const Icon(Icons.logout_rounded, color: AppTheme.danger),
              title: const Text(
                'خروج از پنل ادمین',
                style: TextStyle(
                  color: AppTheme.danger,
                  fontWeight: FontWeight.w700,
                ),
              ),
              onTap: () => state.logout(),
            ),
          ),
        ],
      ),
    );
  }
}
