import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../../../app_shell.dart';
import '../../../core/notifications/push_notification_service.dart';
import '../../admin/data/admin_repository.dart';
import '../../ai_governance/data/ai_governance_repository.dart';
import '../../approvals/data/approvals_repository.dart';
import '../../audit/data/audit_repository.dart';
import '../../billing/data/billing_repository.dart';
import '../../compliance/data/compliance_repository.dart';
import '../../documents/data/documents_repository.dart';
import '../../documents/data/document_security_repository.dart';
import '../../enterprise/data/enterprise_repository.dart';
import '../../integrations/data/integrations_repository.dart';
import '../../migrations/data/migrations_repository.dart';
import '../../notifications/data/notifications_repository.dart';
import '../../operations/data/operations_repository.dart';
import '../../platform/data/platform_repository.dart';
import '../../reports/data/reports_repository.dart';
import '../../search/data/search_repository.dart';
import '../data/auth_repository.dart';
import '../../requests/data/requests_repository.dart';
import 'login_page.dart';

class AuthGate extends StatefulWidget {
  const AuthGate({
    super.key,
    required this.repository,
    this.initialDeepLink,
    this.onLocaleChanged,
  });

  final AuthRepository repository;
  final Uri? initialDeepLink;
  final ValueChanged<Locale>? onLocaleChanged;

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
      _registerPushDevice(session.token);
      return AppShell(
        initialDeepLink: widget.initialDeepLink,
        onLocaleChanged: widget.onLocaleChanged,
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
        documentSecurityRepository: DocumentSecurityRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        notificationsRepository: NotificationsRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        auditRepository: AuditRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        complianceRepository: ComplianceRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
          canManage: session.profile.role == 'ORG_ADMIN',
        ),
        aiGovernanceRepository: AIGovernanceRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        platformRepository: PlatformRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        operationsRepository: OperationsRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        billingRepository: BillingRepository(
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
        integrationsRepository: IntegrationsRepository(
          apiClient: widget.repository.apiClient,
          token: session.token,
        ),
        migrationsRepository: MigrationsRepository(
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

  Future<void> _registerPushDevice(String token) async {
    final pushToken = await PushNotificationService.getToken();
    if (pushToken == null || pushToken.isEmpty) return;
    final platform = kIsWeb
        ? "WEB"
        : defaultTargetPlatform == TargetPlatform.iOS
        ? "IOS"
        : "ANDROID";
    try {
      await widget.repository.apiClient.registerPushDevice(
        token: token,
        pushToken: pushToken,
        platform: platform,
      );
    } catch (_) {
      // Push registration is best effort; authentication must still succeed.
    }
  }

  String _errorMessage(Object error) {
    final message = error.toString();
    return message.startsWith('Exception: ')
        ? message.substring('Exception: '.length)
        : message;
  }
}
