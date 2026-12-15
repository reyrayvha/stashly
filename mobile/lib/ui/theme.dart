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
    datePickerTheme: DatePickerThemeData(
      backgroundColor: BauColors.card,
      surfaceTintColor: const Color(0x00000000),
      elevation: 0,
      shape: const RoundedRectangleBorder(
        side: BorderSide(color: BauColors.ink, width: BauShape.border),
      ),
      headerBackgroundColor: BauColors.cobalt,
      headerForegroundColor: BauColors.onCobalt,
      dayShape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
      yearShape: const WidgetStatePropertyAll(RoundedRectangleBorder()),
      todayBorder: const BorderSide(
        color: BauColors.ink,
        width: BauShape.border,
      ),
      cancelButtonStyle: TextButton.styleFrom(
        foregroundColor: BauColors.ink,
        shape: const RoundedRectangleBorder(),
        textStyle: BauText.labelLg,
      ),
      confirmButtonStyle: TextButton.styleFrom(
        foregroundColor: BauColors.cobalt,
        shape: const RoundedRectangleBorder(),
        textStyle: BauText.labelLg,
      ),
    ),
    dividerTheme: const DividerThemeData(
      color: BauColors.ink,
      thickness: BauShape.border,
      space: 0,
    ),
  );
}
