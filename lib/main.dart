import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:spectral_scan_pro/screens/home_screen.dart';
import 'package:spectral_scan_pro/services/audio_engine.dart';
import 'package:spectral_scan_pro/theme/app_themes.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const SpectralScanApp());
}

class SpectralScanApp extends StatefulWidget {
  const SpectralScanApp({super.key});

  @override
  State<SpectralScanApp> createState() => _SpectralScanAppState();
}

class _SpectralScanAppState extends State<SpectralScanApp>
    with WidgetsBindingObserver {
  final AudioEngine _engine = AudioEngine();

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _engine.initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Automatically releases Android microphone when app moves to background.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.inactive ||
        state == AppLifecycleState.detached) {
      _engine.handleLifecycleChange(true);
    } else if (state == AppLifecycleState.resumed) {
      _engine.handleLifecycleChange(false);
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _engine.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _engine,
      builder: (context, _) {
        final themePreset = AppThemes.byId(_engine.settings.themeId);
        SystemChrome.setSystemUIOverlayStyle(
          SystemUiOverlayStyle(
            statusBarColor: themePreset.surface,
            statusBarIconBrightness:
                themePreset.isDark ? Brightness.light : Brightness.dark,
            systemNavigationBarColor: themePreset.surface,
            systemNavigationBarIconBrightness:
                themePreset.isDark ? Brightness.light : Brightness.dark,
          ),
        );

        return MaterialApp(
          title: 'SpectralScan Pro — Audio Analyzer',
          debugShowCheckedModeBanner: false,
          theme: themePreset.toThemeData(),
          home: HomeScreen(engine: _engine),
        );
      },
    );
  }
}
