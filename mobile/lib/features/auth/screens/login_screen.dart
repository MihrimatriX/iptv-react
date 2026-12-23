import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/xtream/normalize_api_base.dart';
import '../providers/auth_provider.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _apiBaseCtrl = TextEditingController();
  final _usernameCtrl = TextEditingController();
  final _passwordCtrl = TextEditingController();
  final _userAgentCtrl = TextEditingController();
  bool _obscure = true;
  bool _showAdvanced = false;
  int _serverLength = 0;

  @override
  void dispose() {
    _apiBaseCtrl.dispose();
    _usernameCtrl.dispose();
    _passwordCtrl.dispose();
    _userAgentCtrl.dispose();
    super.dispose();
  }

  /// Pasting an M3U link into the server field fills all three fields.
  void _onServerChanged(String text) {
    final pasted = text.length - _serverLength > 1;
    _serverLength = text.length;
    // Not while typing: the password would be cut at its first letter.
    final link = pasted ? parseM3uLink(text) : null;
    if (link == null) return;
    _apiBaseCtrl.text = link.server;
    _usernameCtrl.text = link.username;
    _passwordCtrl.text = link.password;
  }

  Future<void> _submit() async {
    if (ref.read(authProvider).isBusy) return;
    if (!_formKey.currentState!.validate()) return;
    final ok = await ref
        .read(authProvider.notifier)
        .login(
          apiBase: _apiBaseCtrl.text,
          username: _usernameCtrl.text,
          password: _passwordCtrl.text,
          userAgent: _userAgentCtrl.text,
        );
    if (!ok && mounted) {
      final error = ref.read(authProvider).error;
      if (error != null) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text(error)));
      }
    }
  }

  Future<void> _enterDemo() async {
    await ref.read(authProvider.notifier).enterDemo();
  }

  @override
  Widget build(BuildContext context) {
    final auth = ref.watch(authProvider);
    final c = AppColors.of(context);

    return Scaffold(
      backgroundColor: c.background,
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 24),
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 440),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: 24),
                  // Align: a bare Container would be stretched by the column.
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Container(
                      width: 56,
                      height: 56,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(18),
                        gradient: const LinearGradient(
                          begin: Alignment.topLeft,
                          end: Alignment.bottomRight,
                          colors: [AppColors.brandAccent, Color(0xFF38BDF8)],
                        ),
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.brandAccent.withValues(
                              alpha: 0.35,
                            ),
                            blurRadius: 24,
                            offset: const Offset(0, 8),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.live_tv_rounded,
                        color: Colors.white,
                        size: 28,
                      ),
                    ),
                  ),
                  const SizedBox(height: 20),
                  Text(
                    'AFU IPTV Player',
                    style: Theme.of(context).textTheme.displayMedium?.copyWith(
                      fontSize: 28,
                      fontWeight: FontWeight.w700,
                      letterSpacing: -0.8,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Xtream Codes hesabınla canlı TV, filmler ve diziler',
                    style: Theme.of(context).textTheme.bodyLarge
                        ?.copyWith(color: c.textSecondary),
                  ),
                  const SizedBox(height: 32),
                  Form(
                    key: _formKey,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        TextFormField(
                          controller: _apiBaseCtrl,
                          keyboardType: TextInputType.url,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          onChanged: _onServerChanged,
                          decoration: const InputDecoration(
                            labelText: 'Sunucu adresi',
                            hintText: 'http://sunucu.com:8080',
                            helperText: 'M3U bağlantısı da yapıştırabilirsin',
                            prefixIcon: Icon(Icons.link_rounded, size: 20),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Sunucu adresi gerekli';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _usernameCtrl,
                          textInputAction: TextInputAction.next,
                          autocorrect: false,
                          decoration: const InputDecoration(
                            labelText: 'Kullanıcı adı',
                            prefixIcon: Icon(
                              Icons.person_outline_rounded,
                              size: 20,
                            ),
                          ),
                          validator: (v) {
                            if (v == null || v.trim().isEmpty) {
                              return 'Kullanıcı adı gerekli';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 16),
                        TextFormField(
                          controller: _passwordCtrl,
                          obscureText: _obscure,
                          textInputAction: TextInputAction.go,
                          onFieldSubmitted: (_) => _submit(),
                          decoration: InputDecoration(
                            labelText: 'Şifre',
                            prefixIcon: const Icon(
                              Icons.lock_outline_rounded,
                              size: 20,
                            ),
                            suffixIcon: IconButton(
                              onPressed: () =>
                                  setState(() => _obscure = !_obscure),
                              icon: Icon(
                                _obscure
                                    ? Icons.visibility_outlined
                                    : Icons.visibility_off_outlined,
                                size: 20,
                              ),
                            ),
                          ),
                          validator: (v) {
                            if (v == null || v.isEmpty) {
                              return 'Şifre gerekli';
                            }
                            return null;
                          },
                        ),
                        const SizedBox(height: 8),
                        Align(
                          alignment: Alignment.centerLeft,
                          child: TextButton(
                            onPressed: () =>
                                setState(() => _showAdvanced = !_showAdvanced),
                            child: Text(
                              _showAdvanced
                                  ? 'Gelişmiş ayarları gizle'
                                  : 'Gelişmiş (User-Agent)',
                              style: TextStyle(
                                color: c.textTertiary,
                                fontSize: 13,
                              ),
                            ),
                          ),
                        ),
                        if (_showAdvanced) ...[
                          TextFormField(
                            controller: _userAgentCtrl,
                            decoration: const InputDecoration(
                              labelText: 'Özel User-Agent (opsiyonel)',
                              prefixIcon: Icon(
                                Icons.smartphone_rounded,
                                size: 20,
                              ),
                            ),
                          ),
                          const SizedBox(height: 8),
                        ],
                        const SizedBox(height: 8),
                        SizedBox(
                          height: 48,
                          child: ElevatedButton(
                            onPressed: auth.isBusy ? null : _submit,
                            child: auth.isBusy
                                ? const SizedBox(
                                    width: 22,
                                    height: 22,
                                    child: CircularProgressIndicator(
                                      strokeWidth: 2.4,
                                      color: Colors.white,
                                    ),
                                  )
                                : const Text('Bağlan'),
                          ),
                        ),
                        const SizedBox(height: 20),
                        Row(
                          children: [
                            Expanded(child: Divider(color: c.border)),
                            Padding(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 12,
                              ),
                              child: Text(
                                'veya',
                                style: TextStyle(
                                  color: c.textTertiary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                            Expanded(child: Divider(color: c.border)),
                          ],
                        ),
                        const SizedBox(height: 20),
                        OutlinedButton.icon(
                          onPressed: auth.isBusy ? null : _enterDemo,
                          icon: Icon(
                            Icons.auto_awesome_rounded,
                            color: c.accent,
                            size: 20,
                          ),
                          label: const Text('Demo ile dene'),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Kimlik bilgisi olmadan arayüzü keşfet',
                          textAlign: TextAlign.center,
                          style: TextStyle(color: c.textTertiary, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 32),
                  Text(
                    'Kimlik bilgileriniz cihazınızda güvenli depolamada saklanır. '
                    'Yalnızca yasal ve kişisel IPTV abonelikleri için kullanın.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: c.textTertiary,
                      fontSize: 12,
                      height: 1.45,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
