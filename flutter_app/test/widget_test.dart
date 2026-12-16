import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:docflow_flutter/app_shell.dart';
import 'package:docflow_flutter/features/auth/data/auth_repository.dart';
import 'package:docflow_flutter/features/auth/presentation/login_page.dart';

void main() {
  testWidgets('renders the DocFlow dashboard shell', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AppShell()));
    await tester.pumpAndSettle();

    expect(find.text('Workspace overview'), findsOneWidget);
    expect(find.text('Flutter setup complete'), findsOneWidget);
    expect(find.text('Backend integration plan'), findsOneWidget);
  });

  testWidgets('switches to the requests destination', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: AppShell()));

    await tester.tap(find.byKey(const ValueKey('nav-Requests')));
    await tester.pumpAndSettle();

    expect(
      find.text('Approval requests created in your organization.'),
      findsOneWidget,
    );
    expect(find.textContaining('GET/POST /requests/'), findsOneWidget);
  });

  testWidgets('collapses secondary destinations into a responsive More page', (
    tester,
  ) async {
    await tester.binding.setSurfaceSize(const Size(360, 800));
    addTearDown(() => tester.binding.setSurfaceSize(null));

    await tester.pumpWidget(const MaterialApp(home: AppShell()));
    await tester.pumpAndSettle();

    expect(find.byType(NavigationBar), findsOneWidget);
    expect(find.byKey(const ValueKey('nav-Audit logs')), findsNothing);
    expect(find.byKey(const ValueKey('nav-More')), findsOneWidget);

    await tester.tap(find.byKey(const ValueKey('nav-More')));
    await tester.pumpAndSettle();

    expect(find.text('More features'), findsOneWidget);
    expect(find.text('Audit logs'), findsOneWidget);
    expect(find.text('Reports'), findsOneWidget);
  });

  testWidgets('submits the login form', (tester) async {
    var submitted = false;

    await tester.pumpWidget(
      MaterialApp(
        home: LoginPage(
          onSubmit: (username, password) async {
            submitted = username == 'staff' && password == 'secret';
            return null;
          },
        ),
      ),
    );

    await tester.enterText(find.byType(TextFormField).at(0), 'staff');
    await tester.enterText(find.byType(TextFormField).at(1), 'secret');
    await tester.tap(find.text('Sign in'));
    await tester.pumpAndSettle();

    expect(submitted, isTrue);
  });

  testWidgets('filters administrative destinations for a requester', (
    tester,
  ) async {
    const profile = UserProfile(
      id: 7,
      username: 'requester',
      email: 'requester@example.com',
      fullName: 'Requester',
      organization: 'DocFlow',
      department: null,
      role: 'STAFF',
      phone: '',
      designation: '',
    );

    await tester.pumpWidget(
      const MaterialApp(home: AppShell(currentUserProfile: profile)),
    );
    await tester.pumpAndSettle();

    expect(find.byKey(const ValueKey('nav-Administration')), findsNothing);
    expect(find.byKey(const ValueKey('nav-Enterprise')), findsNothing);
    expect(find.byKey(const ValueKey('nav-Requests')), findsOneWidget);
  });
}
