import 'dart:typed_data';

import 'package:flutter/material.dart';

class StudioThemePreset {
  const StudioThemePreset({
    required this.id,
    required this.name,
    required this.brightness,
    required this.background,
    required this.surface,
    required this.surfaceElevated,
    required this.border,
    required this.plotBackground,
    required this.gridMajor,
    required this.gridMinor,
    required this.textPrimary,
    required this.textSecondary,
    required this.textMuted,
    required this.primary,
    required this.secondary,
    required this.peakLine,
    required this.fastLine,
    required this.slowLine,
    required this.danger,
    required this.warning,
    required this.success,
  });

  final String id;
  final String name;
  final Brightness brightness;
  final Color background;
  final Color surface;
  final Color surfaceElevated;
  final Color border;
  final Color plotBackground;
  final Color gridMajor;
  final Color gridMinor;
  final Color textPrimary;
  final Color textSecondary;
  final Color textMuted;
  final Color primary;
  final Color secondary;
  final Color peakLine;
  final Color fastLine;
  final Color slowLine;
  final Color danger;
  final Color warning;
  final Color success;

  bool get isDark => brightness == Brightness.dark;

  ThemeData toThemeData() {
    final scheme = ColorScheme(
      brightness: brightness,
      primary: primary,
      onPrimary: isDark ? const Color(0xFF061014) : Colors.white,
      secondary: secondary,
      onSecondary: isDark ? const Color(0xFF140D04) : Colors.white,
      error: danger,
      onError: Colors.white,
      surface: surface,
      onSurface: textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      brightness: brightness,
      colorScheme: scheme,
      scaffoldBackgroundColor: background,
      cardColor: surface,
      dividerColor: border,
      splashFactory: InkRipple.splashFactory,
      textTheme: TextTheme(
        headlineMedium: TextStyle(
          color: textPrimary,
          fontWeight: FontWeight.w700,
          letterSpacing: -0.6,
        ),
        titleLarge: TextStyle(color: textPrimary, fontWeight: FontWeight.w700, letterSpacing: -0.3),
        titleMedium: TextStyle(
          color: textPrimary,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        bodyMedium: TextStyle(color: textPrimary, fontSize: 14),
        bodySmall: TextStyle(color: textSecondary, fontSize: 12),
        labelSmall: TextStyle(
          color: textMuted,
          fontSize: 11,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.4,
        ),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primary,
        inactiveTrackColor: border,
        thumbColor: primary,
        overlayColor: primary.withValues(alpha: 0.16),
        trackHeight: 3.0,
        thumbShape: const RoundSliderThumbShape(enabledThumbRadius: 6.5),
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? (isDark ? const Color(0xFF061014) : Colors.white)
              : textSecondary,
        ),
        trackColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? primary : surfaceElevated,
        ),
        trackOutlineColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected) ? primary : border,
        ),
      ),
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: const BorderRadius.vertical(top: Radius.circular(22)),
          side: BorderSide(color: border),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: BorderSide(color: border),
        ),
      ),
    );
  }
}

class AppThemes {
  AppThemes._();

  static const List<StudioThemePreset> presets = [
    StudioThemePreset(
      id: 'workbench',
      name: 'Workbench',
      brightness: Brightness.dark,
      background: Color(0xFF101413),
      surface: Color(0xFF181D1C),
      surfaceElevated: Color(0xFF222928),
      border: Color(0xFF34403D),
      plotBackground: Color(0xFF0C100F),
      gridMajor: Color(0xFF2A3532),
      gridMinor: Color(0xFF182020),
      textPrimary: Color(0xFFF2F5EE),
      textSecondary: Color(0xFFB4C0BA),
      textMuted: Color(0xFF8D9A95),
      primary: Color(0xFFC5F04A),
      secondary: Color(0xFFFF9466),
      peakLine: Color(0xFFFF9466),
      fastLine: Color(0xFFC5F04A),
      slowLine: Color(0xFF6CCBFF),
      danger: Color(0xFFFF6B6B),
      warning: Color(0xFFFFC24B),
      success: Color(0xFF5BE0A0),
    ),
    StudioThemePreset(
      id: 'obsidian_cyan',
      name: 'Obsidian Cyan',
      brightness: Brightness.dark,
      background: Color(0xFF090C10),
      surface: Color(0xFF10151C),
      surfaceElevated: Color(0xFF171E28),
      border: Color(0xFF232D3B),
      plotBackground: Color(0xFF070A0E),
      gridMajor: Color(0xFF223042),
      gridMinor: Color(0xFF121A24),
      textPrimary: Color(0xFFECF2F8),
      textSecondary: Color(0xFF93A4B8),
      textMuted: Color(0xFF79899C),
      primary: Color(0xFF22D3EE),
      secondary: Color(0xFFF59E0B),
      peakLine: Color(0xFFF97316),
      fastLine: Color(0xFF22D3EE),
      slowLine: Color(0xFF34D399),
      danger: Color(0xFFED5253),
      warning: Color(0xFFF59E0B),
      success: Color(0xFF10B981),
    ),
    StudioThemePreset(
      id: 'graphite_amber',
      name: 'Graphite Amber',
      brightness: Brightness.dark,
      background: Color(0xFF0D0D0F),
      surface: Color(0xFF151518),
      surfaceElevated: Color(0xFF1E1E22),
      border: Color(0xFF2D2D34),
      plotBackground: Color(0xFF09090B),
      gridMajor: Color(0xFF2A2824),
      gridMinor: Color(0xFF161513),
      textPrimary: Color(0xFFF5F3EE),
      textSecondary: Color(0xFFA8A29E),
      textMuted: Color(0xFF8C8681),
      primary: Color(0xFFF59E0B),
      secondary: Color(0xFF38BDF8),
      peakLine: Color(0xFFFB7185),
      fastLine: Color(0xFFFBBF24),
      slowLine: Color(0xFF38BDF8),
      danger: Color(0xFFF54764),
      warning: Color(0xFFF59E0B),
      success: Color(0xFF22C55E),
    ),
    StudioThemePreset(
      id: 'emerald_scope',
      name: 'Emerald Lab',
      brightness: Brightness.dark,
      background: Color(0xFF070D0B),
      surface: Color(0xFF0D1613),
      surfaceElevated: Color(0xFF14211C),
      border: Color(0xFF1F332B),
      plotBackground: Color(0xFF050A08),
      gridMajor: Color(0xFF19362B),
      gridMinor: Color(0xFF0E1D17),
      textPrimary: Color(0xFFE6F6EF),
      textSecondary: Color(0xFF8BB8A4),
      textMuted: Color(0xFF6C9182),
      primary: Color(0xFF10B981),
      secondary: Color(0xFF34D399),
      peakLine: Color(0xFFFACC15),
      fastLine: Color(0xFF34D399),
      slowLine: Color(0xFF38BDF8),
      danger: Color(0xFFED5352),
      warning: Color(0xFFFACC15),
      success: Color(0xFF10B981),
    ),
    StudioThemePreset(
      id: 'midnight_cobalt',
      name: 'Midnight Cobalt',
      brightness: Brightness.dark,
      background: Color(0xFF080B14),
      surface: Color(0xFF0F1524),
      surfaceElevated: Color(0xFF172036),
      border: Color(0xFF263354),
      plotBackground: Color(0xFF060911),
      gridMajor: Color(0xFF1F2D4D),
      gridMinor: Color(0xFF11192C),
      textPrimary: Color(0xFFEDF2FF),
      textSecondary: Color(0xFF91A4CC),
      textMuted: Color(0xFF7B8CAE),
      primary: Color(0xFF60A5FA),
      secondary: Color(0xFF2DD4BF),
      peakLine: Color(0xFFF472B6),
      fastLine: Color(0xFF60A5FA),
      slowLine: Color(0xFF2DD4BF),
      danger: Color(0xFFFB7185),
      warning: Color(0xFFFBBF24),
      success: Color(0xFF34D399),
    ),
    StudioThemePreset(
      id: 'aurora_violet',
      name: 'Aurora Violet',
      brightness: Brightness.dark,
      background: Color(0xFF0B0912),
      surface: Color(0xFF13101F),
      surfaceElevated: Color(0xFF1D1830),
      border: Color(0xFF2E2747),
      plotBackground: Color(0xFF08060E),
      gridMajor: Color(0xFF282040),
      gridMinor: Color(0xFF151024),
      textPrimary: Color(0xFFF3F0FF),
      textSecondary: Color(0xFFA69BC7),
      textMuted: Color(0xFF8C83A6),
      primary: Color(0xFFA78BFA),
      secondary: Color(0xFF22D3EE),
      peakLine: Color(0xFFFB7185),
      fastLine: Color(0xFFA78BFA),
      slowLine: Color(0xFF22D3EE),
      danger: Color(0xFFFB7185),
      warning: Color(0xFFFBBF24),
      success: Color(0xFF34D399),
    ),
    StudioThemePreset(
      id: 'precision_light',
      name: 'Precision Light',
      brightness: Brightness.light,
      background: Color(0xFFF4F6F9),
      surface: Color(0xFFFFFFFF),
      surfaceElevated: Color(0xFFECEFF4),
      border: Color(0xFFD4DCE6),
      plotBackground: Color(0xFFFAFBFD),
      gridMajor: Color(0xFFCFD8E4),
      gridMinor: Color(0xFFE9EEF5),
      textPrimary: Color(0xFF0F172A),
      textSecondary: Color(0xFF475569),
      textMuted: Color(0xFF616B7E),
      primary: Color(0xFF076EA8),
      secondary: Color(0xFF9D5914),
      peakLine: Color(0xFFDC2626),
      fastLine: Color(0xFF0284C7),
      slowLine: Color(0xFF059669),
      danger: Color(0xFFCB2428),
      warning: Color(0xFF9D5914),
      success: Color(0xFF0B7758),
    ),
  ];

  static const List<int> curvePalette = [
    0xFF22D3EE, // cyan
    0xFFF59E0B, // amber
    0xFF34D399, // emerald
    0xFFF472B6, // pink
    0xFF60A5FA, // blue
    0xFFFB7185, // rose
    0xFFA78BFA, // violet
    0xFFFACC15, // yellow
  ];

  static StudioThemePreset byId(String id) {
    return presets.firstWhere((p) => p.id == id, orElse: () => presets.first);
  }

  static const TextStyle monoStyle = TextStyle(
    fontFamily: 'monospace',
    fontFeatures: [FontFeature.tabularFigures()],
  );
}

class SpectrogramColormap {
  const SpectrogramColormap({required this.id, required this.name, required this.stops});

  final String id;
  final String name;
  final List<Color> stops;

  /// Generates a 256-entry ABGR Uint32 lookup table suitable for ui.PixelFormat.rgba8888.
  Uint32List buildRgbaLut() {
    final lut = Uint32List(256);
    final segments = stops.length - 1;
    for (int i = 0; i < 256; i++) {
      final t = i / 255.0;
      final scaled = t * segments;
      final idx = scaled.floor().clamp(0, segments - 1);
      final localT = scaled - idx;
      final c = Color.lerp(stops[idx], stops[idx + 1], localT)!;
      final r = (c.r * 255.0).round().clamp(0, 255);
      final g = (c.g * 255.0).round().clamp(0, 255);
      final b = (c.b * 255.0).round().clamp(0, 255);
      // Little-endian RGBA8888 byte order: R, G, B, A
      lut[i] = (0xFF << 24) | (b << 16) | (g << 8) | r;
    }
    return lut;
  }

  static const List<SpectrogramColormap> all = [
    SpectrogramColormap(
      id: 'inferno',
      name: 'Inferno',
      stops: [
        Color(0xFF05040A),
        Color(0xFF1F0C48),
        Color(0xFF550F6D),
        Color(0xFF9F2A63),
        Color(0xFFD44842),
        Color(0xFFF57D15),
        Color(0xFFFAC228),
        Color(0xFFFCFFA4),
      ],
    ),
    SpectrogramColormap(
      id: 'cyan_ice',
      name: 'Cyan Ice',
      stops: [
        Color(0xFF04070C),
        Color(0xFF081B2C),
        Color(0xFF0B3C5D),
        Color(0xFF0284C7),
        Color(0xFF22D3EE),
        Color(0xFF67E8F9),
        Color(0xFFE0F9FF),
      ],
    ),
    SpectrogramColormap(
      id: 'viridis',
      name: 'Viridis',
      stops: [
        Color(0xFF0F0422),
        Color(0xFF414487),
        Color(0xFF2A788E),
        Color(0xFF22A884),
        Color(0xFF7AD151),
        Color(0xFFFDE725),
      ],
    ),
    SpectrogramColormap(
      id: 'magma',
      name: 'Magma',
      stops: [
        Color(0xFF040409),
        Color(0xFF221150),
        Color(0xFF5F187F),
        Color(0xFFB73779),
        Color(0xFFF1605D),
        Color(0xFFFEAF77),
        Color(0xFFFCFDBF),
      ],
    ),
    SpectrogramColormap(
      id: 'emerald_lab',
      name: 'Emerald',
      stops: [
        Color(0xFF030806),
        Color(0xFF06291D),
        Color(0xFF0B5C3F),
        Color(0xFF10B981),
        Color(0xFF6EE7B7),
        Color(0xFFECFDF5),
      ],
    ),
    SpectrogramColormap(
      id: 'amber_crt',
      name: 'Amber CRT',
      stops: [
        Color(0xFF070503),
        Color(0xFF2D1605),
        Color(0xFF78350F),
        Color(0xFFD97706),
        Color(0xFFFBBF24),
        Color(0xFFFEF3C7),
      ],
    ),
  ];

  static SpectrogramColormap byId(String id) {
    return all.firstWhere((c) => c.id == id, orElse: () => all.first);
  }
}
