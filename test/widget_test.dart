import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:spectral_scan_pro/screens/home_screen.dart';
import 'package:spectral_scan_pro/screens/onboarding_screen.dart';
import 'package:spectral_scan_pro/services/audio_engine.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

void main() {
  testWidgets('OnboardingScreen displays hero value props and launches cleanly', (tester) async {
    bool launched = false;
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.byId('obsidian_cyan').toThemeData(),
        home: OnboardingScreen(
          theme: AppThemes.byId('obsidian_cyan'),
          onGetStarted: () => launched = true,
        ),
      ),
    );
    await tester.pump(const Duration(milliseconds: 100));

    expect(find.text('Launch Audio Studio'), findsOneWidget);
    await tester.tap(find.text('Launch Audio Studio'));
    await tester.pump();
    expect(launched, isTrue);
  });

  testWidgets('HomeScreen renders all 5 studio modes and toolbar cleanly', (tester) async {
    final engine = AudioEngine();
    await tester.pumpWidget(
      MaterialApp(
        theme: AppThemes.byId('obsidian_cyan').toThemeData(),
        home: HomeScreen(engine: engine),
      ),
    );
    await tester.pump(const Duration(milliseconds: 150));

    expect(find.text('SpectralScan'), findsOneWidget);
    expect(find.text('RTA'), findsOneWidget);
    expect(find.text('Waterfall'), findsOneWidget);
    expect(find.text('Sweep'), findsOneWidget);
    expect(find.text('Impulse'), findsOneWidget);
    expect(find.text('Meter'), findsOneWidget);

    // Switch through key tabs and verify zero overflow / crashes
    await tester.tap(find.text('Meter'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Pitch & Hum Detector'), findsOneWidget);
    expect(find.text('60s Exposure History'), findsOneWidget);

    await tester.tap(find.text('Sweep'));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('Run Sweep'), findsOneWidget);

    engine.dispose();
  });
}
