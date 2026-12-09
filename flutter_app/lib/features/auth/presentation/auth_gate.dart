import 'package:flutter/material.dart';

import '../../../app_shell.dart';
import '../../admin/data/admin_repository.dart';
import '../../approvals/data/approvals_repository.dart';
import '../../documents/data/documents_repository.dart';
import '../../enterprise/data/enterprise_repository.dart';
import '../../notifications/data/notifications_repository.dart';
import '../../reports/data/reports_repository.dart';
import '../../search/data/search_repository.dart';
import '../data/auth_repository.dart';
import '../../requests/data/requests_repository.dart';
import 'login_page.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({super.key, required this.repository, this.initialDeepLink});

  final AuthRepository repository;
  final Uri? initialDeepLink;

  @override
  State<AuthGate> createState() => _AuthGateState();
}

class _AuthGateState extends State<AuthGate> {
  AuthSession? _session;
  String? _error;
  bool _checkingSession = true;

  @override
  void initState() {
    super.initState();
    _restoreSession();
  }

  @override
  Widget build(BuildContext context) {
    if (_checkingSession) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    final session = _session;
    if (session != null) {
      return AppShell(
        initialDeepLink: widget.initialDeepLink,
        displayName: session.profile.displayName,
        onLogout: _logout,
        requestsRepository: RequestsRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        currentUserId: session.profile.id,
        approvalsRepository: ApprovalsRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        documentsRepository: DocumentsRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        notificationsRepository: NotificationsRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        reportsRepository: ReportsRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        adminRepository: AdminRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
          profile: session.profile,
        ),
        enterpriseRepository: EnterpriseRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        currentUserProfile: session.profile,
        searchRepository: SearchRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
      );
    }

    return LoginPage(initialError: _error, onSubmit: _login);
  }

  Future<void> _restoreSession() async {
    try {
      final session = await widget.repository.restoreSession();
      if (!mounted) return;
      setState(() {
        _session = session;
        _checkingSession = false;
      });
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = _errorMessage(error);
        _checkingSession = false;
      });
    }
  }

  Future<String?> _login(String username, String password) async {
    try {
      final session = await widget.repository.login(
        username: username,
        password: password,
      );
      if (!mounted) return null;
      setState(() => _session = session);
      return null;
    } catch (error) {
      return _errorMessage(error);
    }
  }

  Future<void> _logout() async {
    await widget.repository.logout();
    if (!mounted) return;
    setState(() {
      _session = null;
      _error = null;
    });
  }

  String _errorMessage(Object error) {
    final message = error.toString();
    return message.startsWith('Exception: ')
        ? message.substring('Exception: '.length)
        : message;
  }
}
