import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';

import 'core/push/push_providers.dart';
import 'core/router.dart';
import 'features/profile/timezone_sync.dart';
import 'ui/theme.dart';

/// Akar aplikasi: Riverpod + go_router + tema Bauhaus, locale Indonesia.
class StashlyApp extends ConsumerWidget {
  const StashlyApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    ref.watch(pushRegistrarProvider);
    ref.watch(timezoneSyncProvider);
    return MaterialApp.router(
      title: 'Stashly',
      theme: bauTheme(),
      debugShowCheckedModeBanner: false,
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      routerConfig: ref.watch(routerProvider),
    );
  }
}
