import 'package:tonebench/l10n/translations.dart';

/// The current app language. Set from the saved settings before the UI builds.
class AppLanguage {
  const AppLanguage(this.code, this.nativeName);
  final String code;
  final String nativeName;

  static const supported = [
    AppLanguage('en', 'English'),
    AppLanguage('hi', 'हिन्दी'),
    AppLanguage('es', 'Español'),
    AppLanguage('pt', 'Português'),
    AppLanguage('de', 'Deutsch'),
    AppLanguage('fr', 'Français'),
    AppLanguage('ja', '日本語'),
    AppLanguage('ko', '한국어'),
    AppLanguage('id', 'Bahasa Indonesia'),
    AppLanguage('sv', 'Svenska'),
  ];

  static String current = 'en';
}

/// Translates English UI text. Text without a translation stays in English.
/// Values in [args] replace `{name}` markers.
String tr(String english, [Map<String, Object> args = const {}]) {
  var text = translations[AppLanguage.current]?[english] ?? english;
  args.forEach((key, value) => text = text.replaceAll('{$key}', '$value'));
  return text;
}
