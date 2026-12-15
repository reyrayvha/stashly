import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../api/stashly_api.dart';
import '../../core/api_providers.dart';
import '../../core/failure.dart';
import '../../core/push/push_providers.dart';
import '../../ui/bau_banner.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_form_shell.dart';
import '../../ui/bau_text_field.dart';
import '../../ui/bau_toast.dart';
import '../../ui/tokens.dart';
import 'vault_providers.dart';
import 'vault_validation.dart';

/// Gabung brankas lewat kode (VLT-002, 003). [initialCode] datang dari app link `/j/{code}`.
class JoinVaultScreen extends ConsumerStatefulWidget {
  const JoinVaultScreen({super.key, this.initialCode});

  final String? initialCode;

  @override
  ConsumerState<JoinVaultScreen> createState() => _JoinVaultScreenState();
}

class _JoinVaultScreenState extends ConsumerState<JoinVaultScreen> {
  late final _code = TextEditingController(text: _clean(widget.initialCode));
  bool _busy = false;
  String? _error;
  String? _banner;

  static String _clean(String? raw) => (raw ?? '')
      .toUpperCase()
      .split('')
      .where('ABCDEFGHJKLMNPQRSTUVWXYZ23456789'.contains)
      .take(6)
      .join();

  @override
  void dispose() {
    _code.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final code = _code.text.trim().toUpperCase();
    if (!isValidInviteCode(code)) {
      setState(() {
        _error = 'Kode undangan terdiri dari 6 karakter.';
        _banner = null;
      });
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
      _banner = null;
    });
    try {
      final v = await ref
          .read(apiProvider)
          .vaults
          .joinVault(body: JoinVaultRequest(inviteCode: code));
      ref.invalidate(vaultsProvider);
      ref.read(notificationPromptProvider.notifier).request();
      if (!mounted) return;
      showBauToast(context, 'Kamu bergabung ke brankas.');
      context.pushReplacement('/co-save/${v.id}');
    } on Object catch (e) {
      final failure = ApiFailure.from(e);
      if (!mounted) return;
      setState(() {
        _busy = false;
        if (failure is NotFoundFailure) {
          _error = 'Kode tidak ditemukan atau brankas sudah diarsipkan.';
        } else {
          _banner = failure.message;
        }
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return BauFormShell(
      title: 'Gabung brankas',
      fallback: '/co-save',
      child: Padding(
        padding: const EdgeInsets.all(BauSpace.pageMargin),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          spacing: BauSpace.lg,
          children: [
            if (_banner != null) BauBanner(_banner!, tone: BauBannerTone.error),
            BauTextField(
              label: 'Kode undangan',
              controller: _code,
              kind: BauFieldKind.code6,
              errorText: _error,
              helperText: 'Minta kode 6 karakter dari pemilik brankas.',
              enabled: !_busy,
            ),
            BauButton(
              label: 'Gabung',
              onPressed: _busy ? null : _submit,
              loading: _busy,
            ),
          ],
        ),
      ),
    );
  }
}
