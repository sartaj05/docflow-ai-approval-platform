class AppConfig {
  const AppConfig._();

  static const appName = 'DocFlow AI';

  // Override this per target with --dart-define=API_BASE_URL=...
  static const apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://127.0.0.1:8010/api/v1',
  );
}
