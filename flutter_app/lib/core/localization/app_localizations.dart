import 'package:flutter/widgets.dart';

class AppLocalizations {
  const AppLocalizations(this.locale);

  final Locale locale;

  static const supportedLocales = [Locale('en'), Locale('hi'), Locale('es')];
  static const delegate = _AppLocalizationsDelegate();

  static AppLocalizations of(BuildContext context) {
    return Localizations.of<AppLocalizations>(context, AppLocalizations) ??
        const AppLocalizations(Locale('en'));
  }

  String get appTitle => _value('appTitle');
  String get signOut => _value('signOut');
  String get workspaceLabel => _value('workspaceLabel');
  String get language => _value('language');

  String _value(String key) {
    final languageValues = _messages[locale.languageCode] ?? _messages['en']!;
    return languageValues[key] ?? _messages['en']![key] ?? key;
  }
}

const _messages = <String, Map<String, String>>{
  'en': {
    'appTitle': 'DocFlow AI',
    'signOut': 'Sign out',
    'workspaceLabel': 'DocFlow AI approval workspace',
    'language': 'Language',
  },
  'hi': {
    'appTitle': 'DocFlow AI',
    'signOut': 'साइन आउट',
    'workspaceLabel': 'DocFlow AI अनुमोदन कार्यक्षेत्र',
    'language': 'भाषा',
  },
  'es': {
    'appTitle': 'DocFlow AI',
    'signOut': 'Cerrar sesión',
    'workspaceLabel': 'Espacio de aprobaciones de DocFlow AI',
    'language': 'Idioma',
  },
};

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();

  @override
  bool isSupported(Locale locale) =>
      AppLocalizations.supportedLocales.any(
        (item) => item.languageCode == locale.languageCode,
      );

  @override
  Future<AppLocalizations> load(Locale locale) async => AppLocalizations(locale);

  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}
