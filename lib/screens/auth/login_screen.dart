import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';
import 'register_screen.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  bool _isAdminMode = false;
  bool _obscurePassword = true;
  bool _loading = false;

  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();

  @override
  void dispose() {
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final username = _usernameCtrl.text.trim();
    final password = _passwordCtrl.text;
    if (username.isEmpty || password.isEmpty) {
      _showSnack('لطفاً نام کاربری و رمز عبور را وارد کنید.', isError: true);
      return;
    }

    setState(() => _loading = true);
    final appState = context.read<AppState>();
    final error = _isAdminMode
        ? await appState.loginAdmin(username: username, password: password)
        : await appState.loginUser(username: username, password: password);
    if (!mounted) return;
    setState(() => _loading = false);

    if (error != null) {
      _showSnack(error, isError: true);
    }
  }

  void _showSnack(String msg, {bool isError = false}) {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(msg),
        backgroundColor: isError ? AppTheme.danger : AppTheme.accent,
        behavior: SnackBarBehavior.floating,
      ),
    );
  }

  Future<void> _openServerDialog() async {
    final state = context.read<AppState>();
    final ctrl = TextEditingController(text: state.backendUrl);
    final saved = await showDialog<bool>(
      context: context,
      builder: (_) => AlertDialog(
        backgroundColor: AppTheme.surface,
        title: const Text('آدرس سرور بک‌اند'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'آدرس سرور Node.js خود را وارد کنید (مثلاً https://api.domain.com یا http://IP:3000):',
              style: TextStyle(fontSize: 12, color: AppTheme.textSecondary),
            ),
            const SizedBox(height: 12),
            TextField(
              controller: ctrl,
              textDirection: TextDirection.ltr,
              decoration: const InputDecoration(
                hintText: 'https://api.example.com',
                prefixIcon: Icon(Icons.cloud_outlined),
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
            style: ElevatedButton.styleFrom(minimumSize: const Size(100, 42)),
            onPressed: () => Navigator.pop(context, true),
            child: const Text('ذخیره و تست'),
          ),
        ],
      ),
    );
    if (saved == true && mounted) {
      final healthy = await state.setBackendUrl(ctrl.text);
      if (!mounted) return;
      _showSnack(
        healthy
            ? 'اتصال به سرور بک‌اند با موفقیت برقرار شد.'
            : 'آدرس ذخیره شد اما سرور پاسخ نداد (آدرس یا روشن بودن سرور را بررسی کنید).',
        isError: !healthy,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        actions: [
          TextButton.icon(
            onPressed: _openServerDialog,
            icon: const Icon(Icons.cloud_outlined, size: 18, color: AppTheme.accentBlue),
            label: const Text(
              'آدرس سرور',
              style: TextStyle(color: AppTheme.accentBlue, fontSize: 12),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 24),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Logo & Title
                Center(
                  child: Container(
                    width: 82,
                    height: 82,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: LinearGradient(
                        colors: [
                          AppTheme.accent.withOpacity(0.25),
                          AppTheme.accentBlue.withOpacity(0.25),
                        ],
                      ),
                      border: Border.all(
                        color: AppTheme.accent.withOpacity(0.6),
                        width: 1.5,
                      ),
                    ),
                    child: const Icon(
                      Icons.shield_rounded,
                      size: 42,
                      color: AppTheme.accent,
                    ),
                  ),
                ),
                const SizedBox(height: 18),
                const Text(
                  'V2Box Pro',
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: 28,
                    fontWeight: FontWeight.w800,
                    letterSpacing: 0.5,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'کلاینت هوشمند Xray با مدیریت اختصاصی 3x-ui',
                  textAlign: TextAlign.center,
                  style: TextStyle(color: AppTheme.textSecondary, fontSize: 13),
                ),
                const SizedBox(height: 28),

                // Role Switcher (User vs Admin)
                Container(
                  padding: const EdgeInsets.all(4),
                  decoration: BoxDecoration(
                    color: AppTheme.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: Colors.white.withOpacity(0.06)),
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: _RoleTab(
                          title: 'ورود کاربر',
                          icon: Icons.person_outline_rounded,
                          selected: !_isAdminMode,
                          onTap: () => setState(() => _isAdminMode = false),
                        ),
                      ),
                      Expanded(
                        child: _RoleTab(
                          title: 'ورود ادمین',
                          icon: Icons.admin_panel_settings_outlined,
                          selected: _isAdminMode,
                          onTap: () => setState(() => _isAdminMode = true),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 22),

                // Form Card
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextField(
                          controller: _usernameCtrl,
                          textDirection: TextDirection.ltr,
                          decoration: InputDecoration(
                            labelText: _isAdminMode ? 'نام کاربری ادمین' : 'نام کاربری',
                            hintText: _isAdminMode ? 'admin' : 'username',
                            prefixIcon: const Icon(Icons.account_circle_outlined),
                          ),
                        ),
                        const SizedBox(height: 14),
                        TextField(
                          controller: _passwordCtrl,
                          obscureText: _obscurePassword,
                          textDirection: TextDirection.ltr,
                          onSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'رمز عبور',
                            hintText: '••••••••',
                            prefixIcon: const Icon(Icons.lock_outline_rounded),
                            suffixIcon: IconButton(
                              icon: Icon(
                                _obscurePassword
                                    ? Icons.visibility_off_outlined
                                    : Icons.visibility_outlined,
                              ),
                              onPressed: () => setState(
                                () => _obscurePassword = !_obscurePassword,
                              ),
                            ),
                          ),
                        ),
                        if (_isAdminMode) ...[
                          const SizedBox(height: 10),
                          const Text(
                            'اطلاعات پیش‌فرض ادمین: admin / admin123 (قابل تغییر در تنظیمات)',
                            style: TextStyle(
                              fontSize: 11,
                              color: AppTheme.textSecondary,
                            ),
                          ),
                        ],
                        const SizedBox(height: 20),
                        ElevatedButton(
                          onPressed: _loading ? null : _submit,
                          child: _loading
                              ? const SizedBox(
                                  height: 20,
                                  width: 20,
                                  child: CircularProgressIndicator(
                                    strokeWidth: 2,
                                    color: Colors.black,
                                  ),
                                )
                              : Text(_isAdminMode ? 'ورود به پنل مدیریت' : 'ورود به حساب'),
                        ),
                      ],
                    ),
                  ),
                ),

                if (!_isAdminMode) ...[
                  const SizedBox(height: 18),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Text(
                        'حساب کاربری ندارید؟',
                        style: TextStyle(color: AppTheme.textSecondary),
                      ),
                      TextButton(
                        onPressed: () {
                          Navigator.of(context).push(
                            MaterialPageRoute(
                              builder: (_) => const RegisterScreen(),
                            ),
                          );
                        },
                        child: const Text(
                          'ثبت‌نام کنید',
                          style: TextStyle(
                            color: AppTheme.accent,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _RoleTab extends StatelessWidget {
  final String title;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _RoleTab({
    required this.title,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: AnimatedContainer(
        duration: const Duration(milliseconds: 200),
        padding: const EdgeInsets.symmetric(vertical: 12),
        decoration: BoxDecoration(
          color: selected ? AppTheme.accent.withOpacity(0.16) : Colors.transparent,
          borderRadius: BorderRadius.circular(10),
          border: selected
              ? Border.all(color: AppTheme.accent.withOpacity(0.5))
              : null,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(
              icon,
              size: 18,
              color: selected ? AppTheme.accent : AppTheme.textSecondary,
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: TextStyle(
                fontWeight: FontWeight.w700,
                color: selected ? AppTheme.accent : AppTheme.textSecondary,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
