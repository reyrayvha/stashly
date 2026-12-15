import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart' show Scaffold;

import '../../core/auth/auth_providers.dart';
import '../../core/auth/auth_repository.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/tokens.dart';

/// Layar masuk (AUTH-001). Tampilan sementara: desain D-03 belum ada (docs/mobile-plan.md §4.2).
class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key, this.from});

  final String? from;

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  bool _busy = false;
  String? _error;

  Future<void> _google() async {
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await ref.read(authRepositoryProvider).signInWithGoogle();
      ref.read(sessionNoticeProvider.notifier).clear();
    } on AuthException catch (e) {
      if (mounted && e.code != AuthErrorCode.cancelled) {
        setState(() => _error = e.message);
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final notice = ref.watch(sessionNoticeProvider);
    return Scaffold(
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(BauSpace.pageMargin),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Spacer(),
              Semantics(
                header: true,
                child: const Text('STASHLY', style: BauText.displayLg),
              ),
              const SizedBox(height: BauSpace.sm),
              const Text(
                'Catat target tabungan, langganan, dan patungan. Stashly hanya mencatat, tidak memindahkan uang.',
                style: BauText.bodyMd,
              ),
              const SizedBox(height: BauSpace.xl),
              if (notice != null) ...[
                BauBanner(notice, tone: BauBannerTone.info),
                const SizedBox(height: BauSpace.md),
              ],
              if (_error != null) ...[
                BauBanner(_error!, tone: BauBannerTone.error),
                const SizedBox(height: BauSpace.md),
              ],
              BauButton(
                label: 'Masuk dengan Google',
                onPressed: _busy ? null : _google,
                loading: _busy,
              ),
              const SizedBox(height: BauSpace.md),
              BauButton(
                label: 'Masuk dengan email',
                variant: BauButtonVariant.neutral,
                onPressed: _busy
                    ? null
                    : () => context.go(_withFrom('/login/email', widget.from)),
              ),
              const Spacer(),
            ],
          ),
        ),
      ),
    );
  }
}

String _withFrom(String path, String? from) =>
    from == null ? path : '$path?from=${Uri.encodeComponent(from)}';
