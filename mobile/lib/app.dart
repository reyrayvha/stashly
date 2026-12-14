import 'package:material_ui/material_ui.dart';

import 'ui/theme.dart';

/// Akar aplikasi. Navigasi (go_router) dan Riverpod ditambahkan di Fase 1.
class StashlyApp extends StatelessWidget {
  const StashlyApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Stashly',
      theme: bauTheme(),
      debugShowCheckedModeBanner: false,
      locale: const Locale('id'),
      supportedLocales: const [Locale('id')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: const Scaffold(body: Center(child: Text('STASHLY'))),
    );
  }
}
