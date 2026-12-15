// Token desain Stashly (Bauhaus). Sumber nilai: docs/design/design-system.md dan
// docs/mobile-plan.md §3.1. Tidak boleh ada hex atau angka spacing di luar berkas ini.
import 'package:flutter/animation.dart';
import 'package:flutter/painting.dart';

/// Warna inti dan pendukung.
abstract final class BauColors {
  static const cobalt = Color(0xFF1D4ED8);
  static const onCobalt = Color(0xFFFFFFFF);
  static const signalRed = Color(0xFFE63946);
  static const onSignalRed = Color(0xFF111111);
  static const cadmium = Color(0xFFF4D356);
  static const onCadmium = Color(0xFF111111);
  static const ink = Color(0xFF111111);
  static const onInk = Color(0xFFF4F1EA);
  static const paper = Color(0xFFF4F1EA);
  static const card = Color(0xFFFEFCF9);

  static const primaryContainer = Color(0xFFDCE1FF);
  static const onPrimaryContainer = Color(0xFF001551);
  static const secondaryContainer = Color(0xFFFFDAD8);
  static const tertiaryContainer = Color(0xFFFFF0C5);
  static const surfaceContainer = Color(0xFFE5E2DB);
  static const surfaceContainerHigh = Color(0xFFD8D4CB);
  static const onSurfaceVariant = Color(0xFF474742);
  static const outlineVariant = Color(0xFFC9C6C0);

  /// Teks dan garis galat. `signalRed` sebagai teks di atas kertas hanya 3,7:1 (gagal AA).
  static const error = Color(0xFFBB152C);
  static const onError = Color(0xFFFFFFFF);
}

/// Spacing (4 pt grid) dan margin halaman.
abstract final class BauSpace {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double pageMargin = 16;
}

/// Garis dan bentuk: border 2 px ink, radius 0 (atau 2).
abstract final class BauShape {
  static const double border = 2;
  static const double radius = 0;
  static const double radiusSoft = 2;
  static const double minTouch = 48;
}

/// Bayangan keras (blur 0).
abstract final class BauShadow {
  static const lg = [BoxShadow(color: BauColors.ink, offset: Offset(4, 4))];
  static const sm = [BoxShadow(color: BauColors.ink, offset: Offset(2, 2))];
  static const md = [BoxShadow(color: BauColors.ink, offset: Offset(3, 3))];
  static const quickAdd = md;
}

/// Gerak. Bila animasi sistem dimatikan, pakai [Duration.zero].
abstract final class BauMotion {
  static const stateChange = Duration(milliseconds: 100);
  static const surfaceEnter = Duration(milliseconds: 200);
  static const surfaceExit = Duration(milliseconds: 120);
  static const enterCurve = Cubic(0.2, 0, 0, 1);
  static const exitCurve = Cubic(0.3, 0, 1, 1);
}

/// Keluarga font (dibundel; lihat pubspec). Bila belum dibundel, Flutter memakai font bawaan.
abstract final class BauFonts {
  static const grotesk = 'SpaceGrotesk';
  static const body = 'InstrumentSans';
  static const mono = 'SpaceMono';
}

const _tabular = [FontFeature.tabularFigures()];

/// Gaya teks. Semua angka memakai tabular figures.
abstract final class BauText {
  static const displayLg = TextStyle(
    fontFamily: BauFonts.grotesk,
    fontSize: 32,
    height: 36 / 32,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.75,
    fontFeatures: _tabular,
    color: BauColors.ink,
  );
  static const headlineLg = TextStyle(
    fontFamily: BauFonts.grotesk,
    fontSize: 28,
    height: 32 / 28,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.5,
    fontFeatures: _tabular,
    color: BauColors.ink,
  );
  static const headlineMd = TextStyle(
    fontFamily: BauFonts.grotesk,
    fontSize: 22,
    height: 26 / 22,
    fontWeight: FontWeight.w700,
    letterSpacing: -0.25,
    fontFeatures: _tabular,
    color: BauColors.ink,
  );
  static const titleMd = TextStyle(
    fontFamily: BauFonts.grotesk,
    fontSize: 16,
    height: 22 / 16,
    fontWeight: FontWeight.w700,
    fontFeatures: _tabular,
    color: BauColors.ink,
  );
  static const labelLg = TextStyle(
    fontFamily: BauFonts.grotesk,
    fontSize: 13,
    height: 16 / 13,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.8,
    fontFeatures: _tabular,
    color: BauColors.ink,
  );
  static const labelSm = TextStyle(
    fontFamily: BauFonts.grotesk,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w700,
    letterSpacing: 0.5,
    fontFeatures: _tabular,
    color: BauColors.ink,
  );
  static const bodyMd = TextStyle(
    fontFamily: BauFonts.body,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w500,
    fontFeatures: _tabular,
    color: BauColors.ink,
  );
  static const bodySm = TextStyle(
    fontFamily: BauFonts.body,
    fontSize: 12,
    height: 16 / 12,
    fontWeight: FontWeight.w500,
    fontFeatures: _tabular,
    color: BauColors.ink,
  );
  static const mono = TextStyle(
    fontFamily: BauFonts.mono,
    fontSize: 14,
    height: 20 / 14,
    fontWeight: FontWeight.w700,
    fontFeatures: _tabular,
    color: BauColors.ink,
  );
}
