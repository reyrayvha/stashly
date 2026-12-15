import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;

import '../../core/auth/auth_providers.dart';
import '../../core/auth/auth_repository.dart';
import '../../ui/bau_app_bar.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_segmented.dart';
import '../../ui/bau_text_field.dart';
import '../../ui/tokens.dart';

enum _Mode { signIn, signUp }

final _emailRe = RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$');

/// Masuk atau daftar dengan email + password (AUTH-002). Password minimal 8 karakter saat daftar.
/// Lupa password belum ada di spec (keputusan K10 di docs/mobile-plan.md).
class EmailScreen extends ConsumerStatefulWidget {
  const EmailScreen({super.key, this.from});

  final String? from;

  @override
  ConsumerState<EmailScreen> createState() => _EmailScreenState();
}

class _EmailScreenState extends ConsumerState<EmailScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  _Mode _mode = _Mode.signIn;
  bool _busy = false;
  String? _emailError;
  String? _passwordError;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  bool _validate() {
    final email = _email.text.trim();
    final pw = _password.text;
    _emailError = _emailRe.hasMatch(email)
        ? null
        : 'Masukkan email yang valid.';
    _passwordError = switch (_mode) {
      _ when pw.isEmpty => 'Password wajib diisi.',
      _Mode.signUp when pw.length < 8 => 'Password minimal 8 karakter.',
      _ => null,
    };
    return _emailError == null && _passwordError == null;
  }

  Future<void> _submit() async {
    setState(() => _error = null);
    if (!_validate()) {
      setState(() {});
      return;
    }
    setState(() => _busy = true);
    final repo = ref.read(authRepositoryProvider);
    try {
      final email = _email.text.trim();
      if (_mode == _Mode.signIn) {
        await repo.signInWithEmail(email, _password.text);
      } else {
        await repo.signUpWithEmail(email, _password.text);
      }
      ref.read(sessionNoticeProvider.notifier).clear();
    } on AuthException catch (e) {
      if (mounted) setState(() => _error = e.message);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final signUp = _mode == _Mode.signUp;
    return Scaffold(
      body: Column(
        children: [
          BauAppBar(
            title: signUp ? 'Daftar' : 'Masuk',
            onBack: () => context.go(
              widget.from == null
                  ? '/login'
                  : '/login?from=${Uri.encodeComponent(widget.from!)}',
            ),
          ),
          Expanded(
            child: SingleChildScrollView(
              padding: const EdgeInsets.all(BauSpace.pageMargin),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                spacing: BauSpace.md,
                children: [
                  BauSegmented<_Mode>(
                    options: const {
                      _Mode.signIn: 'Masuk',
                      _Mode.signUp: 'Daftar',
                    },
                    value: _mode,
                    onChanged: _busy
                        ? (_) {}
                        : (m) => setState(() {
                            _mode = m;
                            _passwordError = null;
                            _error = null;
                          }),
                  ),
                  if (_error != null)
                    BauBanner(_error!, tone: BauBannerTone.error),
                  BauTextField(
                    label: 'Email',
                    controller: _email,
                    errorText: _emailError,
                    enabled: !_busy,
                  ),
                  BauTextField(
                    label: 'Password',
                    controller: _password,
                    errorText: _passwordError,
                    helperText: signUp ? 'Minimal 8 karakter.' : null,
                    obscure: true,
                    enabled: !_busy,
                  ),
                  BauButton(
                    label: signUp ? 'Daftar' : 'Masuk',
                    onPressed: _busy ? null : _submit,
                    loading: _busy,
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}
