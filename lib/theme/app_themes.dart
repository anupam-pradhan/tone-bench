import 'dart:typed_data';

import 'package:material_ui/material_ui.dart';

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
      onPrimary: isDark ? const Color(0xFF17181A) : Colors.white,
      secondary: secondary,
      onSecondary: isDark ? const Color(0xFF140D04) : Colors.white,
      secondaryContainer: surfaceElevated,
      onSecondaryContainer: textPrimary,
      error: danger,
      onError: Colors.white,
      surface: surface,
      onSurface: textPrimary,
    );

    return ThemeData(
      useMaterial3: true,
      fontFamily: 'Barlow',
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
          letterSpacing: -0.2,
        ),
        titleLarge: TextStyle(color: textPrimary, fontWeight: FontWeight.w700, letterSpacing: -0.3),
        titleMedium: TextStyle(
          color: textPrimary,
          fontWeight: FontWeight.w600,
          letterSpacing: -0.1,
        ),
        bodyLarge: TextStyle(color: textPrimary, fontSize: 16, letterSpacing: 0),
        bodyMedium: TextStyle(color: textPrimary, fontSize: 14, letterSpacing: 0),
        bodySmall: TextStyle(color: textSecondary, fontSize: 12),
        labelSmall: TextStyle(color: textMuted, fontSize: 11, fontWeight: FontWeight.w600),
      ),
      sliderTheme: SliderThemeData(
        activeTrackColor: primary,
        inactiveTrackColor: border,
        thumbColor: primary,
        overlayColor: primary.withValues(alpha: 0.16),
        trackHeight: 6,
        thumbShape: const FaderThumb(),
        trackShape: const RoundedRectSliderTrackShape(),
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(shape: _control, textStyle: _label),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          shape: _control,
          foregroundColor: textPrimary,
          side: BorderSide(color: textMuted),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(shape: _control, foregroundColor: textPrimary),
      ),
      iconButtonTheme: IconButtonThemeData(style: IconButton.styleFrom(shape: _control)),
      popupMenuTheme: PopupMenuThemeData(
        color: surfaceElevated,
        surfaceTintColor: Colors.transparent,
        shape: _control,
      ),
      snackBarTheme: SnackBarThemeData(
        backgroundColor: textPrimary,
        contentTextStyle: TextStyle(fontFamily: 'Barlow', color: background, fontSize: 14),
        shape: _control,
      ),
      switchTheme: SwitchThemeData(
        thumbColor: WidgetStateProperty.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? (isDark ? const Color(0xFF17181A) : Colors.white)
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
          borderRadius: const BorderRadius.vertical(top: Radius.circular(28)),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: surface,
        surfaceTintColor: Colors.transparent,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(28)),
      ),
    );
  }
}

/// Corner sizes. Large areas are rounder than the controls inside them.
class AppRadius {
  AppRadius._();
  static const double card = 20;
  static const double control = 14;
}

const _control = RoundedRectangleBorder(
  borderRadius: BorderRadius.all(Radius.circular(AppRadius.control)),
);
const _label = TextStyle(fontFamily: 'Barlow', fontSize: 16, fontWeight: FontWeight.w600);

/// A slider handle shaped like the fader on a mixing desk.
class FaderThumb extends SliderComponentShape {
  const FaderThumb();

  @override
  Size getPreferredSize(bool isEnabled, bool isDiscrete) => const Size(14, 26);

  @override
  void paint(
    PaintingContext context,
    Offset center, {
    required Animation<double> activationAnimation,
    required Animation<double> enableAnimation,
    required bool isDiscrete,
    required TextPainter labelPainter,
    required RenderBox parentBox,
    required SliderThemeData sliderTheme,
    required TextDirection textDirection,
    required double value,
    required double textScaleFactor,
    required Size sizeWithOverflow,
  }) {
    final canvas = context.canvas;
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromCenter(center: center, width: 14, height: 26),
        const Radius.circular(7),
      ),
      Paint()..color = sliderTheme.thumbColor!,
    );
    canvas.drawLine(
      center.translate(0, -5),
      center.translate(0, 5),
      Paint()
        ..color = const Color(0x99000000)
        ..strokeWidth = 1.5,
    );
  }
}

class AppThemes {
  AppThemes._();

  static const List<StudioThemePreset> presets = [
    StudioThemePreset(
      id: 'workbench',
      name: 'Dark',
      brightness: Brightness.dark,
      background: Color(0xFF17181A),
      surface: Color(0xFF1F2123),
      surfaceElevated: Color(0xFF2A2C2F),
      border: Color(0xFF3D4044),
      plotBackground: Color(0xFF101113),
      gridMajor: Color(0xFF34373B),
      gridMinor: Color(0xFF202225),
      textPrimary: Color(0xFFF1F1EF),
      textSecondary: Color(0xFFBDBFC1),
      textMuted: Color(0xFF9FA2A5),
      primary: Color(0xFFF2C230),
      secondary: Color(0xFFF0805E),
      peakLine: Color(0xFFF0805E),
      fastLine: Color(0xFFF2C230),
      slowLine: Color(0xFF8FB4CE),
      danger: Color(0xFFFF8A78),
      warning: Color(0xFFF5A15A),
      success: Color(0xFF9CC79A),
    ),
    StudioThemePreset(
      id: 'paper',
      name: 'Light',
      brightness: Brightness.light,
      background: Color(0xFFE3E5E6),
      surface: Color(0xFFEFF0F0),
      surfaceElevated: Color(0xFFD5D9DB),
      border: Color(0xFFB4B8BB),
      plotBackground: Color(0xFFFCFCF8),
      gridMajor: Color(0xFFB9CDBD),
      gridMinor: Color(0xFFE2EBE2),
      textPrimary: Color(0xFF17191B),
      textSecondary: Color(0xFF43484C),
      textMuted: Color(0xFF555B60),
      primary: Color(0xFF1B3F94),
      secondary: Color(0xFFA33A1C),
      peakLine: Color(0xFFB8321C),
      fastLine: Color(0xFF1B3F94),
      slowLine: Color(0xFF4F7F5B),
      danger: Color(0xFFA8201A),
      warning: Color(0xFF8A4300),
      success: Color(0xFF1F6136),
    ),
    StudioThemePreset(
      id: 'phosphor',
      name: 'Green screen',
      brightness: Brightness.dark,
      background: Color(0xFF121512),
      surface: Color(0xFF191D19),
      surfaceElevated: Color(0xFF232923),
      border: Color(0xFF384238),
      plotBackground: Color(0xFF0B0E0B),
      gridMajor: Color(0xFF2A3A2B),
      gridMinor: Color(0xFF172018),
      textPrimary: Color(0xFFE4EFE3),
      textSecondary: Color(0xFFAFC2AE),
      textMuted: Color(0xFF93A892),
      primary: Color(0xFF7FDB86),
      secondary: Color(0xFFD9D26A),
      peakLine: Color(0xFFD9D26A),
      fastLine: Color(0xFF7FDB86),
      slowLine: Color(0xFF6FA9A0),
      danger: Color(0xFFFF8F7C),
      warning: Color(0xFFF0B25C),
      success: Color(0xFF7FDB86),
    ),
    StudioThemePreset(
      id: 'night',
      name: 'Red for dark rooms',
      brightness: Brightness.dark,
      background: Color(0xFF100707),
      surface: Color(0xFF180B0B),
      surfaceElevated: Color(0xFF210F0F),
      border: Color(0xFF4A2020),
      plotBackground: Color(0xFF0A0404),
      gridMajor: Color(0xFF3A1818),
      gridMinor: Color(0xFF220E0E),
      textPrimary: Color(0xFFFF9C8F),
      textSecondary: Color(0xFFE9806F),
      textMuted: Color(0xFFD6705F),
      primary: Color(0xFFFF6B57),
      secondary: Color(0xFFFFB3A6),
      peakLine: Color(0xFFFFB3A6),
      fastLine: Color(0xFFFF6B57),
      slowLine: Color(0xFFB4493B),
      danger: Color(0xFFFFC2B8),
      warning: Color(0xFFFF9C8F),
      success: Color(0xFFFF9C8F),
    ),
  ];

  /// Mid tones that stay readable on both the dark and the light chart.
  static const List<int> curvePalette = [
    0xFF3E9BD6, // blue
    0xFFE0872E, // orange
    0xFF3BAA6E, // green
    0xFFC563A6, // magenta
    0xFFD8504A, // red
    0xFF8C7BE0, // violet
    0xFFB0922A, // ochre
    0xFF5C9EA6, // teal
  ];

  static StudioThemePreset byId(String id) {
    return presets.firstWhere((p) => p.id == id, orElse: () => presets.first);
  }

  static const TextStyle monoStyle = TextStyle(
    fontFamily: 'Barlow Semi Condensed',
    fontWeight: FontWeight.w500,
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

  /// Used with the red theme, so the waterfall does not light up a dark room.
  static const red = SpectrogramColormap(
    id: 'red',
    name: 'Red',
    stops: [Color(0xFF0A0404), Color(0xFF5A1712), Color(0xFFD9503F), Color(0xFFFFB3A6)],
  );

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
