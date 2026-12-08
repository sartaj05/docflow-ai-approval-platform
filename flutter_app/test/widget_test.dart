import 'package:docflow_flutter/app.dart';
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('renders the DocFlow dashboard shell', (tester) async {
    await tester.pumpWidget(const DocFlowApp());

    expect(find.text('Workspace overview'), findsOneWidget);
    expect(find.text('Flutter setup complete'), findsOneWidget);
    expect(find.text('Backend integration plan'), findsOneWidget);
  });

  testWidgets('switches to the requests destination', (tester) async {
    await tester.pumpWidget(const DocFlowApp());

    await tester.tap(find.byKey(const ValueKey('nav-Requests')));
    await tester.pumpAndSettle();

    expect(
      find.text('Approval requests created in your organization.'),
      findsOneWidget,
    );
    expect(find.textContaining('GET/POST /requests/'), findsOneWidget);
  });
}
