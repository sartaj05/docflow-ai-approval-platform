import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/theme/app_theme.dart';
import 'core/localization/app_localizations.dart';
import 'core/network/api_client.dart';
import 'core/storage/token_storage.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/presentation/auth_gate.dart';

class DocFlowApp extends StatefulWidget {
  const DocFlowApp({super.key, this.initialDeepLink});

  final Uri? initialDeepLink;

  @override
  State<DocFlowApp> createState() => _DocFlowAppState();
}

class _DocFlowAppState extends State<DocFlowApp> {
  Locale? _locale;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DocFlow AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      locale: _locale,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      supportedLocales: AppLocalizations.supportedLocales,
      home: AuthGate(
        initialDeepLink: widget.initialDeepLink,
        onLocaleChanged: (locale) => setState(() => _locale = locale),
        repository: AuthRepository(
          apiClient: ApiClient(),
          storage: TokenStorage(),
        ),
      ),
    );
  }
}
