import 'package:docflow_flutter/core/localization/app_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/widgets.dart';

void main() {
  test('supports localized accessibility labels', () async {
    final hindi = await AppLocalizations.delegate.load(const Locale('hi'));

    expect(hindi.signOut, 'साइन आउट');
    expect(hindi.workspaceLabel, contains('अनुमोदन'));
  });
}
