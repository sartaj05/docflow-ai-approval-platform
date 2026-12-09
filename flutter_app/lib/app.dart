import 'package:flutter/material.dart';

import 'core/theme/app_theme.dart';
import 'core/network/api_client.dart';
import 'core/storage/token_storage.dart';
import 'features/auth/data/auth_repository.dart';
import 'features/auth/presentation/auth_gate.dart';

class DocFlowApp extends StatelessWidget {
  const DocFlowApp({super.key, this.initialDeepLink});

  final Uri? initialDeepLink;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'DocFlow AI',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light(),
      home: AuthGate(
        initialDeepLink: initialDeepLink,
        repository: AuthRepository(
          apiClient: ApiClient(),
          storage: TokenStorage(),
        ),
      ),
    );
  }
}
