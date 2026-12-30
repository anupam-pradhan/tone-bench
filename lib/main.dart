import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter/services.dart';
import 'package:tonebench/l10n/tr.dart';
import 'package:tonebench/screens/home_screen.dart';
import 'package:tonebench/services/audio_engine.dart';
import 'package:tonebench/services/billing_service.dart';
import 'package:tonebench/services/session_logger.dart';
import 'package:tonebench/theme/app_themes.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const ToneBenchApp());
}

class ToneBenchApp extends StatefulWidget {
  const ToneBenchApp({super.key});

  @override
  State<ToneBenchApp> createState() => _ToneBenchAppState();
}

class _ToneBenchAppState extends State<ToneBenchApp> with WidgetsBindingObserver {
  final AudioEngine _engine = AudioEngine();
  final BillingService _billingService = BillingService();
  final SessionLogger _sessionLogger = SessionLogger();

  @override
  void initState() {
    super.initState();
    LicenseRegistry.addLicense(() async* {
      yield LicenseEntryWithLineBreaks([
        'Barlow',
      ], await rootBundle.loadString('assets/fonts/OFL.txt'));
    });
    WidgetsBinding.instance.addObserver(this);
    _engine.sessionLogger = _sessionLogger;
    _engine.initialize();
    _billingService.initialize();
    _sessionLogger.initialize();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    // Permission dialogs only make the app inactive, so the microphone is
    // released once the app is really in the background.
    if (state == AppLifecycleState.paused ||
        state == AppLifecycleState.hidden ||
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
    _billingService.dispose();
    _sessionLogger.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: _engine,
      builder: (context, _) {
        AppLanguage.current = _engine.settings.languageCode;
        final themePreset = AppThemes.byId(_engine.settings.themeId);
        SystemChrome.setSystemUIOverlayStyle(
          SystemUiOverlayStyle(
            statusBarColor: themePreset.surface,
            statusBarIconBrightness: themePreset.isDark ? Brightness.light : Brightness.dark,
            systemNavigationBarColor: themePreset.surface,
            systemNavigationBarIconBrightness: themePreset.isDark
                ? Brightness.light
                : Brightness.dark,
          ),
        );

        return MaterialApp(
          title: 'ToneBench',
          debugShowCheckedModeBanner: false,
          theme: themePreset.toThemeData(),
          home: HomeScreen(
            engine: _engine,
            billing: _billingService,
            sessionLogger: _sessionLogger,
          ),
        );
      },
    );
  }
}
