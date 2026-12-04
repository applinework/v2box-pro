import 'package:flutter/material.dart';
import 'package:provider/provider.dart';

import '../../providers/app_state.dart';
import '../../theme/app_theme.dart';

class PanelConnectTab extends StatefulWidget {
  const PanelConnectTab({super.key});

  @override
  State<PanelConnectTab> createState() => _PanelConnectTabState();
}

class _PanelConnectTabState extends State<PanelConnectTab> {
  late final TextEditingController _urlCtrl;
  late final TextEditingController _basePathCtrl;
  late final TextEditingController _userCtrl;
  late final TextEditingController _passCtrl;
  late final TextEditingController _defaultGbCtrl;
  late final TextEditingController _defaultDaysCtrl;
  late final TextEditingController _limitIpCtrl;
  bool _allowSelfSigned = true;
  bool _obscurePass = true;

  @override
  void initState() {
    super.initState();
    final cfg = context.read<AppState>().panelConfig;
    _urlCtrl = TextEditingController(text: cfg.baseUrl);
    _basePathCtrl = TextEditingController(text: cfg.webBasePath);
    _userCtrl = TextEditingController(text: cfg.username);
    _passCtrl = TextEditingController(text: cfg.password);
    _defaultGbCtrl = TextEditingController(text: cfg.defaultTrafficGb.toString());
    _defaultDaysCtrl = TextEditingController(text: cfg.defaultExpiryDays.toString());
    _limitIpCtrl = TextEditingController(text: cfg.defaultLimitIp.toString());
    _allowSelfSigned = cfg.allowSelfSignedCert;
  }

  @override
  void dispose() {
    _urlCtrl.dispose();
    _basePathCtrl.dispose();
    _userCtrl.dispose();
    _passCtrl.dispose();
    _defaultGbCtrl.dispose();
    _defaultDaysCtrl.dispose();
    _limitIpCtrl.dispose();
    super.dispose();
  }

  Future<void> _connect() async {
    final state = context.read<AppState>();
    final updated = state.panelConfig.copyWith(
      baseUrl: _urlCtrl.text.trim(),
      webBasePath: _basePathCtrl.text.trim(),
      username: _userCtrl.text.trim(),
      password: _passCtrl.text,
      allowSelfSignedCert: _allowSelfSigned,
      defaultTrafficGb: int.tryParse(_defaultGbCtrl.text.trim()) ?? 50,
      defaultExpiryDays: int.tryParse(_defaultDaysCtrl.text.trim()) ?? 30,
      defaultLimitIp: int.tryParse(_limitIpCtrl.text.trim()) ?? 2,
    );

    final err = await state.connectAndSavePanel(updated);
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          err ??
              'اتصال به پنل 3x-ui با موفقیت برقرار شد و ${state.inbounds.length} اینباند دریافت گردید.',
        ),
        backgroundColor: err != null ? AppTheme.danger : AppTheme.accent,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = context.watch<AppState>();
    final connected = state.panelConfig.isConnected;

    return Scaffold(
      appBar: AppBar(title: const Text('اتصال به پنل 3x-ui')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          // Connection Status Banner
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              color: (connected ? AppTheme.accent : AppTheme.warning)
                  .withOpacity(0.12),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: (connected ? AppTheme.accent : AppTheme.warning)
                    .withOpacity(0.45),
              ),
            ),
            child: Row(
              children: [
                Icon(
                  connected ? Icons.cloud_done_rounded : Icons.cloud_off_rounded,
                  color: connected ? AppTheme.accent : AppTheme.warning,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        connected ? 'پنل 3x-ui متصل است' : 'هنوز به پنل متصل نشده‌اید',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          color: connected ? AppTheme.accent : AppTheme.warning,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        connected
                            ? '${state.inbounds.length} اینباند شناسایی شد • ${state.panelConfig.selectedInboundIds.length} اینباند برای ساخت خودکار انتخاب شده'
                            : 'اطلاعات سرور 3x-ui خود را وارد کرده و روی دکمه اتصال بزنید.',
                        style: const TextStyle(
                          fontSize: 12,
                          color: AppTheme.textSecondary,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Panel Credentials Card
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'مشخصات سرور 3x-ui',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  TextField(
                    controller: _urlCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'آدرس پنل (URL + Port)',
                      hintText: 'https://server.example.com:2053',
                      prefixIcon: Icon(Icons.link_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _basePathCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'مسیر پنل / Web Base Path (اختیاری)',
                      hintText: '/mysecretpath',
                      prefixIcon: Icon(Icons.route_rounded),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _userCtrl,
                    textDirection: TextDirection.ltr,
                    decoration: const InputDecoration(
                      labelText: 'نام کاربری پنل 3x-ui',
                      hintText: 'admin',
                      prefixIcon: Icon(Icons.person_outline),
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _passCtrl,
                    obscureText: _obscurePass,
                    textDirection: TextDirection.ltr,
                    decoration: InputDecoration(
                      labelText: 'رمز عبور پنل 3x-ui',
                      prefixIcon: const Icon(Icons.lock_outline),
                      suffixIcon: IconButton(
                        icon: Icon(
                          _obscurePass
                              ? Icons.visibility_off_outlined
                              : Icons.visibility_outlined,
                        ),
                        onPressed: () =>
                            setState(() => _obscurePass = !_obscurePass),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    value: _allowSelfSigned,
                    onChanged: (v) => setState(() => _allowSelfSigned = v),
                    activeColor: AppTheme.accent,
                    title: const Text(
                      'پذیرش گواهی SSL خودامضا (Self-Signed)',
                      style: TextStyle(fontSize: 13),
                    ),
                    subtitle: const Text(
                      'برای سرورهایی که با IP و HTTPS بدون دامنه متصل می‌شوند',
                      style: TextStyle(fontSize: 11, color: AppTheme.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 14),

          // Default Provisioning Quotas
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'تنظیمات پیش‌فرض ساخت کاربر جدید',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w700),
                  ),
                  const SizedBox(height: 14),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _defaultGbCtrl,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'حجم (GB)',
                            hintText: '50',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _defaultDaysCtrl,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'مدت (روز)',
                            hintText: '30',
                          ),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: TextField(
                          controller: _limitIpCtrl,
                          keyboardType: TextInputType.number,
                          textDirection: TextDirection.ltr,
                          decoration: const InputDecoration(
                            labelText: 'محدودیت IP',
                            hintText: '2',
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),

          const SizedBox(height: 18),

          ElevatedButton.icon(
            onPressed: state.isBusy ? null : _connect,
            icon: state.isBusy
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.black,
                    ),
                  )
                : const Icon(Icons.sync_rounded),
            label: const Text('اتصال به پنل و دریافت خودکار اینباندها'),
          ),
          const SizedBox(height: 24),
        ],
      ),
    );
  }
}
