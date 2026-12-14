// Tema Bauhaus: bukan tampilan Material bawaan (border 2 px ink, radius 0, bayangan keras).
import 'package:material_ui/material_ui.dart';

import 'tokens.dart';

ThemeData bauTheme() {
  const scheme = ColorScheme.light(
    primary: BauColors.cobalt,
    onPrimary: BauColors.onCobalt,
    secondary: BauColors.signalRed,
    onSecondary: BauColors.onSignalRed,
    tertiary: BauColors.cadmium,
    onTertiary: BauColors.onCadmium,
    error: BauColors.error,
    onError: BauColors.onError,
    surface: BauColors.paper,
    onSurface: BauColors.ink,
    outline: BauColors.ink,
    outlineVariant: BauColors.outlineVariant,
  );
  return ThemeData(
    useMaterial3: true,
    colorScheme: scheme,
    scaffoldBackgroundColor: BauColors.paper,
    fontFamily: BauFonts.body,
    splashFactory: NoSplash.splashFactory,
    visualDensity: VisualDensity.standard,
    dividerTheme: const DividerThemeData(
      color: BauColors.ink,
      thickness: BauShape.border,
      space: 0,
    ),
  );
}
