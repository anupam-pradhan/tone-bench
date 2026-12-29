import 'dart:math' as math;
import 'package:flutter/material.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({
    super.key,
    required this.theme,
    required this.onGetStarted,
  });

  final StudioThemePreset theme;
  final VoidCallback onGetStarted;

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _anim;

  @override
  void initState() {
    super.initState();
    _anim = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
  }

  @override
  void dispose() {
    _anim.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = widget.theme;

    return Scaffold(
      backgroundColor: t.background,
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 20),
            child: ConstrainedBox(
              constraints: BoxConstraints(
                minHeight: math.max(0, constraints.maxHeight - 36),
              ),
              child: IntrinsicHeight(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Container(
                          width: 34,
                          height: 34,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            gradient: LinearGradient(colors: [t.primary, t.secondary]),
                          ),
                          child: Icon(
                            Icons.graphic_eq_rounded,
                            size: 20,
                            color: t.isDark ? const Color(0xFF061014) : Colors.white,
                          ),
                        ),
                        const SizedBox(width: 10),
                        Text(
                          'SpectralScan Pro',
                          style: TextStyle(
                            color: t.textPrimary,
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            letterSpacing: -0.3,
                          ),
                        ),
                        const Spacer(),
                        TextButton(
                          onPressed: widget.onGetStarted,
                          child: Text('Skip', style: TextStyle(color: t.textSecondary)),
                        ),
                      ],
                    ),
                    const SizedBox(height: 16),
                    // Live animated hero spectrum banner
                    Container(
                      height: 148,
                      width: double.infinity,
                      decoration: BoxDecoration(
                        color: t.plotBackground,
                        borderRadius: BorderRadius.circular(22),
                        border: Border.all(color: t.border),
                      ),
                      clipBehavior: Clip.antiAlias,
                      child: AnimatedBuilder(
                        animation: _anim,
                        builder: (_, _) => CustomPaint(
                          painter: _HeroWavePainter(
                            theme: t,
                            phase: _anim.value * math.pi * 2.0,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 20),
                    Text(
                      'Studio-Grade Sound\nAnalysis in Your Pocket',
                      style: TextStyle(
                        color: t.textPrimary,
                        fontSize: 26,
                        fontWeight: FontWeight.w800,
                        letterSpacing: -0.8,
                        height: 1.12,
                      ),
                    ),
                    const SizedBox(height: 8),
                    Text(
                      'Real-time FFT, split waterfall, acoustic sine sweeps, SPL safety meter & notched tinnitus relief — 100% offline with zero ads.',
                      style: TextStyle(
                        color: t.textSecondary,
                        fontSize: 13.0,
                        height: 1.4,
                      ),
                    ),
                    const SizedBox(height: 18),
                    _featureRow(t, Icons.stacked_line_chart_rounded, 'Split RTA + Waterfall', 'FFT line, ISO 31-band 1/3-oct bars & Peak Hold reset', t.primary),
                    const SizedBox(height: 12),
                    _featureRow(t, Icons.sensors_rounded, 'Sweeps, IR & Room Health', 'RT60, EDT, C50/C80, EDC curve & FRD crossover export', t.secondary),
                    const SizedBox(height: 12),
                    _featureRow(t, Icons.shield_rounded, 'Zero Ads • Offline Private', 'Audio stays in RAM. Mic auto-releases in background.', t.success),
                    const Spacer(),
                    const SizedBox(height: 18),
                    SizedBox(
                      width: double.infinity,
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: widget.onGetStarted,
                        icon: const Icon(Icons.arrow_forward_rounded, size: 20),
                        label: const Text(
                          'Launch Audio Studio',
                          style: TextStyle(fontSize: 15, fontWeight: FontWeight.w800),
                        ),
                        style: FilledButton.styleFrom(
                          backgroundColor: t.primary,
                          foregroundColor: t.isDark ? const Color(0xFF061014) : Colors.white,
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(16),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _featureRow(
    StudioThemePreset t,
    IconData icon,
    String title,
    String subtitle,
    Color color,
  ) {
    return Row(
      children: [
        Container(
          width: 38,
          height: 38,
          decoration: BoxDecoration(
            color: color.withValues(alpha: 0.14),
            borderRadius: BorderRadius.circular(11),
            border: Border.all(color: color.withValues(alpha: 0.35)),
          ),
          child: Icon(icon, size: 20, color: color),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                title,
                style: TextStyle(
                  color: t.textPrimary,
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                subtitle,
                style: TextStyle(color: t.textSecondary, fontSize: 11.4),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _HeroWavePainter extends CustomPainter {
  _HeroWavePainter({required this.theme, required this.phase});

  final StudioThemePreset theme;
  final double phase;

  @override
  void paint(Canvas canvas, Size size) {
    final grid = Paint()
      ..color = theme.gridMinor
      ..strokeWidth = 0.8;
    for (int i = 1; i < 6; i++) {
      final y = size.height * i / 6;
      canvas.drawLine(Offset(0, y), Offset(size.width, y), grid);
    }
    for (int i = 1; i < 8; i++) {
      final x = size.width * i / 8;
      canvas.drawLine(Offset(x, 0), Offset(x, size.height), grid);
    }

    void drawWave(double amp, double freq, double speed, Color color, bool fill) {
      final path = Path();
      final fillPath = Path()..moveTo(0, size.height);
      const steps = 120;
      for (int i = 0; i <= steps; i++) {
        final nx = i / steps;
        final env = math.sin(nx * math.pi);
        final y = size.height * 0.62 -
            (math.sin(nx * math.pi * freq + phase * speed) * 0.55 +
                    math.cos(nx * math.pi * (freq * 1.9) - phase * speed * 1.3) * 0.45) *
                amp *
                env *
                size.height;
        final x = nx * size.width;
        if (i == 0) {
          path.moveTo(x, y);
        } else {
          path.lineTo(x, y);
        }
        fillPath.lineTo(x, y);
      }
      if (fill) {
        fillPath
          ..lineTo(size.width, size.height)
          ..close();
        canvas.drawPath(
          fillPath,
          Paint()
            ..shader = LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                color.withValues(alpha: 0.30),
                color.withValues(alpha: 0.01),
              ],
            ).createShader(Offset.zero & size),
        );
      }
      canvas.drawPath(
        path,
        Paint()
          ..color = color
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.0,
      );
    }

    drawWave(0.28, 4.0, 1.0, theme.slowLine.withValues(alpha: 0.7), false);
    drawWave(0.36, 5.5, 2.0, theme.primary, true);
    drawWave(0.22, 8.0, 1.5, theme.secondary.withValues(alpha: 0.85), false);
  }

  @override
  bool shouldRepaint(covariant _HeroWavePainter oldDelegate) => true;
}
