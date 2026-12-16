import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'features/auth/data/auth_repository.dart';
import 'core/localization/app_localizations.dart';
import 'core/navigation/deep_link_router.dart';
import 'features/admin/data/admin_repository.dart';
import 'features/admin/presentation/admin_page.dart';
import 'features/approvals/data/approvals_repository.dart';
import 'features/approvals/presentation/approval_inbox_page.dart';
import 'features/audit/data/audit_repository.dart';
import 'features/audit/presentation/audit_page.dart';
import 'features/ai_governance/data/ai_governance_repository.dart';
import 'features/ai_governance/presentation/ai_governance_page.dart';
import 'features/billing/data/billing_repository.dart';
import 'features/billing/presentation/billing_page.dart';
import 'features/compliance/data/compliance_repository.dart';
import 'features/compliance/presentation/compliance_page.dart';
import 'features/dashboard/presentation/dashboard_page.dart';
import 'features/documents/data/documents_repository.dart';
import 'features/documents/data/document_security_repository.dart';
import 'features/documents/presentation/document_manager_page.dart';
import 'features/documents/presentation/document_security_page.dart';
import 'features/documents/presentation/documents_page.dart';
import 'features/enterprise/data/enterprise_repository.dart';
import 'features/enterprise/presentation/enterprise_page.dart';
import 'features/integrations/data/integrations_repository.dart';
import 'features/integrations/presentation/integrations_page.dart';
import 'features/migrations/data/migrations_repository.dart';
import 'features/migrations/presentation/migrations_page.dart';
import 'features/notifications/data/notifications_repository.dart';
import 'features/notifications/presentation/notifications_page.dart';
import 'features/operations/data/operations_repository.dart';
import 'features/operations/presentation/operations_page.dart';
import 'features/platform/data/platform_repository.dart';
import 'features/platform/presentation/platform_page.dart';
import 'features/reports/data/reports_repository.dart';
import 'features/reports/presentation/reports_page.dart';
import 'features/search/data/search_repository.dart';
import 'features/search/presentation/search_page.dart';
import 'features/requests/data/requests_repository.dart';
import 'features/requests/presentation/requests_page.dart';
import 'features/shared/presentation/placeholder_page.dart';
import 'features/shared/presentation/more_features_page.dart';

class AppShell extends StatefulWidget {
  const AppShell({
    super.key,
    this.displayName,
    this.onLogout,
    this.requestsRepository,
    this.currentUserId,
    this.approvalsRepository,
    this.documentsRepository,
    this.documentSecurityRepository,
    this.notificationsRepository,
    this.auditRepository,
    this.complianceRepository,
    this.aiGovernanceRepository,
    this.platformRepository,
    this.operationsRepository,
    this.billingRepository,
    this.reportsRepository,
    this.adminRepository,
    this.enterpriseRepository,
    this.integrationsRepository,
    this.migrationsRepository,
    this.currentUserProfile,
    this.initialDeepLink,
    this.searchRepository,
    this.onLocaleChanged,
  });

  final String? displayName;
  final Future<void> Function()? onLogout;
  final RequestsRepository? requestsRepository;
  final int? currentUserId;
  final ApprovalsRepository? approvalsRepository;
  final DocumentsRepository? documentsRepository;
  final DocumentSecurityRepository? documentSecurityRepository;
  final NotificationsRepository? notificationsRepository;
  final AuditRepository? auditRepository;
  final ComplianceRepository? complianceRepository;
  final AIGovernanceRepository? aiGovernanceRepository;
  final PlatformRepository? platformRepository;
  final OperationsRepository? operationsRepository;
  final BillingRepository? billingRepository;
  final ReportsRepository? reportsRepository;
  final AdminRepository? adminRepository;
  final EnterpriseRepository? enterpriseRepository;
  final IntegrationsRepository? integrationsRepository;
  final MigrationsRepository? migrationsRepository;
  final UserProfile? currentUserProfile;
  final Uri? initialDeepLink;
  final SearchRepository? searchRepository;
  final ValueChanged<Locale>? onLocaleChanged;

  @override
  State<AppShell> createState() => _AppShellState();
}

class _AppShellState extends State<AppShell> {
  int _selectedIndex = 0;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _openInitialDeepLink());
  }

  List<_Destination> get _destinations => [
    const _Destination(
      label: 'Dashboard',
      icon: Icons.dashboard_outlined,
      selectedIcon: Icons.dashboard,
      page: DashboardPage(),
    ),
    const _Destination(
      label: 'Requests',
      icon: Icons.description_outlined,
      selectedIcon: Icons.description,
      page: PlaceholderPage(
        title: 'Requests',
        description: 'Approval requests created in your organization.',
        backendPath: 'GET/POST /requests/',
        icon: Icons.description_outlined,
      ),
    ),
    const _Destination(
      label: 'Approval Inbox',
      icon: Icons.pending_actions_outlined,
      selectedIcon: Icons.pending_actions,
      page: PlaceholderPage(
        title: 'Approval Inbox',
        description: 'Review, comment on, approve, or reject assigned steps.',
        backendPath:
            'GET /inbox/ and POST /approval-steps/{id}/approve|reject|comment/',
        icon: Icons.pending_actions_outlined,
      ),
    ),
    const _Destination(
      label: 'Documents',
      icon: Icons.folder_open_outlined,
      selectedIcon: Icons.folder,
      page: PlaceholderPage(
        title: 'Documents',
        description:
            'Attachments, OCR processing, AI review, and secure downloads.',
        backendPath: 'GET/POST /requests/{id}/attachments/',
        icon: Icons.folder_open_outlined,
      ),
    ),
    const _Destination(
      label: 'More',
      icon: Icons.more_horiz,
      selectedIcon: Icons.more_horiz,
      page: PlaceholderPage(
        title: 'More features',
        description:
            'Notifications, reports, search, audit logs, workflows, and settings.',
        backendPath: 'GET /notifications/, /reports/, /audit-logs/, /profile/',
        icon: Icons.apps_outlined,
      ),
    ),
    const _Destination(
      label: 'Reports',
      icon: Icons.analytics_outlined,
      selectedIcon: Icons.analytics,
      page: PlaceholderPage(
        title: 'Reports',
        description:
            'Approval turnaround, department performance, SLA, risk, and exports.',
        backendPath: 'GET /reports/summary/ and /reports/*.csv',
        icon: Icons.analytics_outlined,
      ),
    ),
    const _Destination(
      label: 'Administration',
      icon: Icons.settings_outlined,
      selectedIcon: Icons.settings,
      page: PlaceholderPage(
        title: 'Administration',
        description:
            'Workspace options, policies, delegations, and profile settings.',
        backendPath: 'GET /workflows/, /departments/, /policies/',
        icon: Icons.settings_outlined,
      ),
    ),
    const _Destination(
      label: 'Enterprise',
      icon: Icons.business_center_outlined,
      selectedIcon: Icons.business_center,
      page: PlaceholderPage(
        title: 'Enterprise',
        description:
            'Users, SSO, SCIM, webhooks, and reusable request templates.',
        backendPath: 'GET/POST /identity/, /webhooks/, /templates/',
        icon: Icons.business_center_outlined,
      ),
    ),
    const _Destination(
      label: 'Search',
      icon: Icons.search_outlined,
      selectedIcon: Icons.search,
      page: PlaceholderPage(
        title: 'Search',
        description: 'Search authorized records and reuse saved filters.',
        backendPath: 'GET /search/ and /search/saved-filters/',
        icon: Icons.search_outlined,
      ),
    ),
    const _Destination(
      label: 'Integrations',
      icon: Icons.integration_instructions_outlined,
      selectedIcon: Icons.integration_instructions,
      page: PlaceholderPage(
        title: 'Integrations',
        description: 'Storage, accounting, and chat integration connections.',
        backendPath: 'GET/POST /integrations/storage/, /accounting/, /chat/',
        icon: Icons.integration_instructions_outlined,
      ),
    ),
    const _Destination(
      label: 'Data migrations',
      icon: Icons.swap_vertical_circle_outlined,
      selectedIcon: Icons.swap_vertical_circle,
      page: PlaceholderPage(
        title: 'Data migrations',
        description: 'Validate, import, export, and restore workspace data.',
        backendPath: 'GET/POST /data/migrations/',
        icon: Icons.swap_vertical_circle_outlined,
      ),
    ),
    const _Destination(
      label: 'Audit logs',
      icon: Icons.history_outlined,
      selectedIcon: Icons.history,
      page: PlaceholderPage(
        title: 'Audit logs',
        description: 'Review organization activity and verify the audit chain.',
        backendPath:
            'GET /audit-logs/, /audit-logs/verify/, /audit-logs/export/',
        icon: Icons.history_outlined,
      ),
    ),
    const _Destination(
      label: 'Compliance',
      icon: Icons.privacy_tip_outlined,
      selectedIcon: Icons.privacy_tip,
      page: PlaceholderPage(
        title: 'Compliance',
        description:
            'Legal holds, privacy exports, and compliance processing health.',
        backendPath: 'GET/POST /compliance/legal-holds/ and /compliance/dsar/',
        icon: Icons.privacy_tip_outlined,
      ),
    ),
    const _Destination(
      label: 'AI governance',
      icon: Icons.psychology_outlined,
      selectedIcon: Icons.psychology,
      page: PlaceholderPage(
        title: 'AI governance',
        description:
            'Manage AI prompts, model versions, evaluations, and drift quality.',
        backendPath: 'GET/POST /ai-governance/prompts/ and /models/',
        icon: Icons.psychology_outlined,
      ),
    ),
    const _Destination(
      label: 'Platform controls',
      icon: Icons.tune_outlined,
      selectedIcon: Icons.tune,
      page: PlaceholderPage(
        title: 'Platform controls',
        description:
            'Feature flags, maintenance settings, rate limits, and encryption keys.',
        backendPath:
            'GET/PATCH /platform/settings/ and /security/encryption-keys/',
        icon: Icons.tune_outlined,
      ),
    ),
    const _Destination(
      label: 'Document security',
      icon: Icons.shield_outlined,
      selectedIcon: Icons.shield,
      page: PlaceholderPage(
        title: 'Document security',
        description:
            'Watermarks, DLP requirements, download roles, and protected files.',
        backendPath: 'GET/POST /documents/security-policy/',
        icon: Icons.shield_outlined,
      ),
    ),
    const _Destination(
      label: 'Operations',
      icon: Icons.auto_fix_high_outlined,
      selectedIcon: Icons.auto_fix_high,
      page: PlaceholderPage(
        title: 'Operations',
        description:
            'Service accounts, API keys, automation rules, and execution history.',
        backendPath: 'GET/POST /service-accounts/ and /automation/rules/',
        icon: Icons.auto_fix_high_outlined,
      ),
    ),
    const _Destination(
      label: 'Billing',
      icon: Icons.credit_score_outlined,
      selectedIcon: Icons.credit_score,
      page: PlaceholderPage(
        title: 'Billing',
        description: 'Subscription plans, quotas, and current-period usage.',
        backendPath: 'GET /billing/plans/ and /billing/usage/',
        icon: Icons.credit_score_outlined,
      ),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    final destinations = _destinationsForCurrentSession();
    final mobileDestinations = [
      ...destinations.take(4),
      _Destination(
        label: 'More',
        icon: Icons.more_horiz,
        selectedIcon: Icons.more_horiz,
        page: MoreFeaturesPage(
          features: [
            for (final destination in destinations.skip(4))
              MoreFeature(
                label: destination.label,
                icon: destination.icon,
                page: destination.page,
              ),
          ],
        ),
      ),
    ];
    final l10n = AppLocalizations.of(context);

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.arrowRight, alt: true): () =>
            _selectDestination((_selectedIndex + 1) % destinations.length),
        const SingleActivator(LogicalKeyboardKey.arrowLeft, alt: true): () =>
            _selectDestination(
              (_selectedIndex - 1 + destinations.length) % destinations.length,
            ),
      },
      child: Focus(
        autofocus: true,
        child: Semantics(
          namesRoute: true,
          label: l10n.workspaceLabel,
          child: LayoutBuilder(
            builder: (context, constraints) {
              final isWide = constraints.maxWidth >= 960;
              final activeDestinations = isWide
                  ? destinations
                  : mobileDestinations;
              final activeIndex = isWide
                  ? _selectedIndex
                  : (_selectedIndex < 4 ? _selectedIndex : 4);
              final selected = activeDestinations[activeIndex];

              return Scaffold(
                appBar: AppBar(
                  title: Row(
                    children: [
                      const Icon(Icons.account_tree_outlined),
                      const SizedBox(width: 10),
                      Text(
                        isWide ? l10n.appTitle : selected.label,
                        style: const TextStyle(fontWeight: FontWeight.w800),
                      ),
                    ],
                  ),
                  actions: [
                    if (widget.displayName != null)
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: Center(
                          child: Text(
                            widget.displayName!,
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ),
                      ),
                    if (isWide)
                      Padding(
                        padding: const EdgeInsets.only(right: 20),
                        child: Center(
                          child: Text(
                            'API v1',
                            style: Theme.of(context).textTheme.labelMedium,
                          ),
                        ),
                      ),
                    if (widget.onLocaleChanged != null)
                      PopupMenuButton<Locale>(
                        tooltip: l10n.language,
                        icon: const Icon(Icons.language),
                        onSelected: widget.onLocaleChanged,
                        itemBuilder: (context) => [
                          for (final locale
                              in AppLocalizations.supportedLocales)
                            PopupMenuItem<Locale>(
                              value: locale,
                              child: Text(locale.languageCode.toUpperCase()),
                            ),
                        ],
                      ),
                    if (widget.onLogout != null)
                      IconButton(
                        tooltip: l10n.signOut,
                        onPressed: widget.onLogout,
                        icon: const Icon(Icons.logout),
                      ),
                  ],
                ),
                body: Row(
                  children: [
                    if (isWide)
                      NavigationRail(
                        selectedIndex: _selectedIndex,
                        onDestinationSelected: _selectDestination,
                        labelType: NavigationRailLabelType.all,
                        backgroundColor: Colors.white,
                        leading: Padding(
                          padding: const EdgeInsets.only(bottom: 16),
                          child: CircleAvatar(
                            backgroundColor: Theme.of(
                              context,
                            ).colorScheme.primaryContainer,
                            child: Icon(
                              Icons.account_tree_outlined,
                              color: Theme.of(
                                context,
                              ).colorScheme.onPrimaryContainer,
                            ),
                          ),
                        ),
                        destinations: [
                          for (final destination in destinations)
                            NavigationRailDestination(
                              icon: Icon(destination.icon),
                              selectedIcon: Icon(destination.selectedIcon),
                              label: Text(destination.label),
                            ),
                        ],
                      ),
                    Expanded(child: selected.page),
                  ],
                ),
                bottomNavigationBar: isWide
                    ? null
                    : NavigationBar(
                        selectedIndex: activeIndex,
                        onDestinationSelected: (index) =>
                            _selectDestination(index),
                        destinations: [
                          for (final destination in mobileDestinations)
                            NavigationDestination(
                              key: ValueKey('nav-${destination.label}'),
                              icon: Icon(destination.icon),
                              selectedIcon: Icon(destination.selectedIcon),
                              label: destination.label,
                            ),
                        ],
                      ),
              );
            },
          ),
        ),
      ),
    );
  }

  void _selectDestination(int index) {
    setState(() => _selectedIndex = index);
  }

  Future<void> _openInitialDeepLink() async {
    final uri = widget.initialDeepLink;
    final requestsRepository = widget.requestsRepository;
    if (uri == null || requestsRepository == null || !mounted) return;
    final target = DeepLinkTarget.parse(uri);
    if (target == null) return;
    final request = await requestsRepository.fetchRequest(target.requestId);
    if (!mounted) return;
    if (target.openDocuments && widget.documentsRepository != null) {
      await Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => DocumentManagerPage(
            repository: widget.documentsRepository!,
            requestId: request.id,
            requestNumber: request.requestNumber,
            canUpload:
                request.status == 'DRAFT' &&
                request.createdById == widget.currentUserId,
          ),
        ),
      );
      return;
    }
    await Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RequestDetailPage(
          repository: requestsRepository,
          requestId: request.id,
          requestNumber: request.requestNumber,
          currentUserId: widget.currentUserId,
        ),
      ),
    );
  }

  List<_Destination> _destinationsForCurrentSession() {
    final destinations = _destinations;
    final currentUserProfile = widget.currentUserProfile;
    final reportsRepository = widget.reportsRepository;
    final notificationsRepository = widget.notificationsRepository;
    if (reportsRepository != null || notificationsRepository != null) {
      final dashboardIndex = destinations.indexWhere(
        (destination) => destination.label == 'Dashboard',
      );
      destinations[dashboardIndex] = _Destination(
        label: 'Dashboard',
        icon: Icons.dashboard_outlined,
        selectedIcon: Icons.dashboard,
        page: DashboardPage(
          reportsRepository: reportsRepository,
          notificationsRepository: notificationsRepository,
        ),
      );
    }
    final repository = widget.requestsRepository;
    if (repository != null) {
      final requestIndex = destinations.indexWhere(
        (destination) => destination.label == 'Requests',
      );
      destinations[requestIndex] = _Destination(
        label: 'Requests',
        icon: Icons.description_outlined,
        selectedIcon: Icons.description,
        page: RequestsPage(
          repository: repository,
          currentUserId: widget.currentUserId,
        ),
      );
    }
    final approvalsRepository = widget.approvalsRepository;
    if (approvalsRepository != null) {
      final approvalIndex = destinations.indexWhere(
        (destination) => destination.label == 'Approval Inbox',
      );
      destinations[approvalIndex] = _Destination(
        label: 'Approval Inbox',
        icon: Icons.pending_actions_outlined,
        selectedIcon: Icons.pending_actions,
        page: ApprovalInboxPage(repository: approvalsRepository),
      );
    }
    final documentsRepository = widget.documentsRepository;
    final requestsRepository = widget.requestsRepository;
    if (documentsRepository != null && requestsRepository != null) {
      final documentsIndex = destinations.indexWhere(
        (destination) => destination.label == 'Documents',
      );
      destinations[documentsIndex] = _Destination(
        label: 'Documents',
        icon: Icons.folder_open_outlined,
        selectedIcon: Icons.folder,
        page: DocumentsPage(
          requestsRepository: requestsRepository,
          documentsRepository: documentsRepository,
          currentUserId: widget.currentUserId,
          canReviewAi:
              currentUserProfile?.role == 'ORG_ADMIN' ||
              currentUserProfile?.role == 'AUDITOR',
        ),
      );
    }
    if (notificationsRepository != null) {
      final moreIndex = destinations.indexWhere(
        (destination) => destination.label == 'More',
      );
      destinations[moreIndex] = _Destination(
        label: 'Notifications',
        icon: Icons.notifications_none_outlined,
        selectedIcon: Icons.notifications,
        page: NotificationsPage(repository: notificationsRepository),
      );
    }
    if (reportsRepository != null) {
      final reportsIndex = destinations.indexWhere(
        (destination) => destination.label == 'Reports',
      );
      destinations[reportsIndex] = _Destination(
        label: 'Reports',
        icon: Icons.analytics_outlined,
        selectedIcon: Icons.analytics,
        page: ReportsPage(repository: reportsRepository),
      );
    }
    final adminRepository = widget.adminRepository;
    if (adminRepository != null) {
      final adminIndex = destinations.indexWhere(
        (destination) => destination.label == 'Administration',
      );
      destinations[adminIndex] = _Destination(
        label: 'Administration',
        icon: Icons.settings_outlined,
        selectedIcon: Icons.settings,
        page: AdminPage(repository: adminRepository),
      );
    }
    final enterpriseRepository = widget.enterpriseRepository;
    if (enterpriseRepository != null && currentUserProfile != null) {
      final enterpriseIndex = destinations.indexWhere(
        (destination) => destination.label == 'Enterprise',
      );
      destinations[enterpriseIndex] = _Destination(
        label: 'Enterprise',
        icon: Icons.business_center_outlined,
        selectedIcon: Icons.business_center,
        page: EnterprisePage(
          repository: enterpriseRepository,
          profile: currentUserProfile,
        ),
      );
    }
    final integrationsRepository = widget.integrationsRepository;
    if (integrationsRepository != null &&
        currentUserProfile?.role == 'ORG_ADMIN') {
      final integrationsIndex = destinations.indexWhere(
        (destination) => destination.label == 'Integrations',
      );
      destinations[integrationsIndex] = _Destination(
        label: 'Integrations',
        icon: Icons.integration_instructions_outlined,
        selectedIcon: Icons.integration_instructions,
        page: IntegrationsPage(repository: integrationsRepository),
      );
    }
    final migrationsRepository = widget.migrationsRepository;
    if (migrationsRepository != null &&
        currentUserProfile?.role == 'ORG_ADMIN') {
      final migrationsIndex = destinations.indexWhere(
        (destination) => destination.label == 'Data migrations',
      );
      destinations[migrationsIndex] = _Destination(
        label: 'Data migrations',
        icon: Icons.swap_vertical_circle_outlined,
        selectedIcon: Icons.swap_vertical_circle,
        page: MigrationsPage(repository: migrationsRepository),
      );
    }
    final searchRepository = widget.searchRepository;
    if (searchRepository != null) {
      final searchIndex = destinations.indexWhere(
        (destination) => destination.label == 'Search',
      );
      destinations[searchIndex] = _Destination(
        label: 'Search',
        icon: Icons.search_outlined,
        selectedIcon: Icons.search,
        page: SearchPage(repository: searchRepository),
      );
    }
    final auditRepository = widget.auditRepository;
    if (auditRepository != null) {
      final auditIndex = destinations.indexWhere(
        (destination) => destination.label == 'Audit logs',
      );
      destinations[auditIndex] = _Destination(
        label: 'Audit logs',
        icon: Icons.history_outlined,
        selectedIcon: Icons.history,
        page: AuditPage(repository: auditRepository),
      );
    }
    final complianceRepository = widget.complianceRepository;
    final canViewCompliance =
        currentUserProfile?.role == 'ORG_ADMIN' ||
        currentUserProfile?.role == 'AUDITOR';
    if (complianceRepository != null && canViewCompliance) {
      final complianceIndex = destinations.indexWhere(
        (destination) => destination.label == 'Compliance',
      );
      destinations[complianceIndex] = _Destination(
        label: 'Compliance',
        icon: Icons.privacy_tip_outlined,
        selectedIcon: Icons.privacy_tip,
        page: CompliancePage(
          repository: complianceRepository,
          canManage: currentUserProfile?.role == 'ORG_ADMIN',
        ),
      );
    }
    final aiGovernanceRepository = widget.aiGovernanceRepository;
    if (aiGovernanceRepository != null && canViewCompliance) {
      final aiGovernanceIndex = destinations.indexWhere(
        (destination) => destination.label == 'AI governance',
      );
      destinations[aiGovernanceIndex] = _Destination(
        label: 'AI governance',
        icon: Icons.psychology_outlined,
        selectedIcon: Icons.psychology,
        page: AIGovernancePage(
          repository: aiGovernanceRepository,
          canManage: true,
        ),
      );
    }
    final platformRepository = widget.platformRepository;
    if (platformRepository != null && currentUserProfile?.role == 'ORG_ADMIN') {
      final platformIndex = destinations.indexWhere(
        (destination) => destination.label == 'Platform controls',
      );
      destinations[platformIndex] = _Destination(
        label: 'Platform controls',
        icon: Icons.tune_outlined,
        selectedIcon: Icons.tune,
        page: PlatformPage(repository: platformRepository),
      );
    }
    final documentSecurityRepository = widget.documentSecurityRepository;
    final canViewDocumentSecurity =
        currentUserProfile?.role == 'ORG_ADMIN' ||
        currentUserProfile?.role == 'AUDITOR';
    if (documentSecurityRepository != null && canViewDocumentSecurity) {
      final securityIndex = destinations.indexWhere(
        (destination) => destination.label == 'Document security',
      );
      destinations[securityIndex] = _Destination(
        label: 'Document security',
        icon: Icons.shield_outlined,
        selectedIcon: Icons.shield,
        page: DocumentSecurityPage(
          repository: documentSecurityRepository,
          canManage: currentUserProfile?.role == 'ORG_ADMIN',
        ),
      );
    }
    final operationsRepository = widget.operationsRepository;
    if (operationsRepository != null &&
        currentUserProfile?.role == 'ORG_ADMIN') {
      final operationsIndex = destinations.indexWhere(
        (destination) => destination.label == 'Operations',
      );
      destinations[operationsIndex] = _Destination(
        label: 'Operations',
        icon: Icons.auto_fix_high_outlined,
        selectedIcon: Icons.auto_fix_high,
        page: OperationsPage(repository: operationsRepository),
      );
    }
    final billingRepository = widget.billingRepository;
    if (billingRepository != null && currentUserProfile != null) {
      final billingIndex = destinations.indexWhere(
        (destination) => destination.label == 'Billing',
      );
      destinations[billingIndex] = _Destination(
        label: 'Billing',
        icon: Icons.credit_score_outlined,
        selectedIcon: Icons.credit_score,
        page: BillingPage(
          repository: billingRepository,
          canManage: currentUserProfile.role == 'ORG_ADMIN',
        ),
      );
    }
    return destinations
        .where((destination) => _canAccessDestination(
              destination.label,
              currentUserProfile?.role,
            ))
        .toList(growable: false);
  }

  bool _canAccessDestination(String label, String? role) {
    // A shell without a session is kept usable for previews and widget tests.
    if (role == null || role.isEmpty) return true;

    const workspaceRoles = {
      'ORG_ADMIN',
      'DEPARTMENT_HEAD',
      'STAFF',
      'APPROVER',
      'AUDITOR',
    };
    const approvalRoles = {'ORG_ADMIN', 'DEPARTMENT_HEAD', 'APPROVER'};
    const auditRoles = {'ORG_ADMIN', 'AUDITOR'};

    switch (label) {
      case 'Approval Inbox':
        return approvalRoles.contains(role);
      case 'Administration':
      case 'Enterprise':
      case 'Integrations':
      case 'Data migrations':
      case 'Platform controls':
      case 'Operations':
      case 'Billing':
        return role == 'ORG_ADMIN';
      case 'Audit logs':
      case 'Compliance':
      case 'AI governance':
      case 'Document security':
        return auditRoles.contains(role);
      case 'Dashboard':
      case 'Requests':
      case 'Documents':
      case 'More':
      case 'Reports':
      case 'Search':
        return workspaceRoles.contains(role);
      default:
        return false;
    }
  }
}

class _Destination {
  const _Destination({
    required this.label,
    required this.icon,
    required this.selectedIcon,
    required this.page,
  });

  final String label;
  final IconData icon;
  final IconData selectedIcon;
  final Widget page;
}
