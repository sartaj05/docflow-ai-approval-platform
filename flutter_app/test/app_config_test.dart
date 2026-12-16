import 'package:docflow_flutter/core/config/app_config.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('uses the Django local development port by default', () {
    expect(AppConfig.apiBaseUrl, 'http://127.0.0.1:8000/api/v1');
  });
}
