import 'package:material_ui/material_ui.dart';
import 'package:stashly/ui/theme.dart';

/// Membungkus widget uji dengan tema Bauhaus, locale id, dan animasi dimatikan.
Widget host(Widget child, {double width = 390}) {
  return MaterialApp(
    theme: bauTheme(),
    debugShowCheckedModeBanner: false,
    locale: const Locale('id'),
    home: MediaQuery(
      data: const MediaQueryData(disableAnimations: true),
      child: Scaffold(
        body: Align(
          alignment: Alignment.topLeft,
          child: SizedBox(width: width, child: child),
        ),
      ),
    ),
  );
}
