import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../core/cache/db_providers.dart';
import '../../core/push/push_client.dart';
import '../../core/push/push_providers.dart';
import '../../ui/bau_button.dart';
import '../../ui/bau_sheet.dart';
import '../../ui/tokens.dart';

const _promptedKey = 'push.prompted';

/// Kartu pra-izin notifikasi (AUTH-012). Hanya tampil bila izin OS belum diputuskan dan kartu ini
/// belum pernah tampil; "Izinkan" memicu dialog sistem, "Nanti saja" menutup tanpa meminta lagi.
Future<void> maybeAskNotificationPermission(
  BuildContext context,
  WidgetRef ref,
) async {
  final client = ref.read(pushClientProvider);
  if (await client.permission() != PushPermission.notDetermined) return;
  final db = ref.read(appDatabaseProvider);
  if (await db.getPref(_promptedKey) != null) return;
  await db.setPref(_promptedKey, '1');
  if (!context.mounted) return;
  final allow = await showBauSheet<bool>(
    context,
    title: 'Nyalakan pengingat?',
    // Layar penuh (mis. detail brankas yang baru dibuka) bisa berada di atas shell.
    useRootNavigator: true,
    builder: (sheet) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      spacing: BauSpace.md,
      children: [
        const Text(
          'Stashly mengirim notifikasi 3 hari sebelum langganan terpotong dan saat teman setor ke brankas.',
          style: BauText.bodyMd,
        ),
        BauButton(
          label: 'Izinkan',
          onPressed: () => Navigator.of(sheet).pop(true),
        ),
        BauButton(
          label: 'Nanti saja',
          variant: BauButtonVariant.neutral,
          onPressed: () => Navigator.of(sheet).pop(false),
        ),
      ],
    ),
  );
  if (allow == true) await client.requestPermission();
}
