from django.urls import path

from apps.api.audit_feed_view import AuditFeedView
from apps.api.audit_export_view import AuditExportView
from apps.api.audit_verify_view import AuditChainVerificationView
from apps.api.template_views import (
    RequestTemplateDetailView,
    RequestTemplateListView,
    RequestTemplateUseView,
)
from apps.api.certificate_download_view import RequestCertificateDownloadAPIView
from apps.api.certificate_metadata_view import RequestCertificateMetadataAPIView
from apps.api.delegation_candidates_view import DelegationCandidatesAPIView
from apps.api.delegation_create_view import DelegationCreateAPIView
from apps.api.delegation_deactivate_view import DelegationDeactivateAPIView
from apps.api.delegation_list_view import DelegationListAPIView
from apps.api.discussion_create_view import RequestDiscussionCreateView
from apps.api.discussion_delete_view import RequestDiscussionDeleteView
from apps.api.discussion_list_view import RequestDiscussionListView
from apps.api.discussion_reply_view import RequestDiscussionReplyView
from apps.api.global_search_view import GlobalSearchAPIView
from apps.api.policy_catalog_view import PolicyCatalogAPIView
from apps.api.policy_evaluations_view import PolicyEvaluationHistoryAPIView
from apps.api.policy_simulation_view import PolicySimulationAPIView
from apps.api.profile_read_view import CurrentProfileView
from apps.api.profile_update_view import CurrentProfileUpdateView
from apps.api.webhook_views import (
    WebhookDeliveryListView,
    WebhookDeliveryReplayView,
    WebhookEndpointDetailView,
    WebhookEndpointListView,
)
from apps.api.request_audit_view import RequestAuditHistoryView
from apps.api.request_watch_preferences_view import RequestWatchPreferencesAPIView
from apps.api.request_watchers_view import RequestWatchersAPIView
from apps.api.search_suggestions_view import RequestSearchSuggestionsView
from apps.api.saved_filter_views import SavedSearchFilterDetailView, SavedSearchFilterView
from apps.api.ai_review_views import AIReviewDecisionView, AIReviewQueueView
from apps.api.identity_views import IdentityProviderConfigView, SCIMTokenView
from apps.api.signature_views import SignatureActionView, SignatureWorkflowView
from apps.api.user_admin_views import (
    UserAdminDetailView,
    UserAdminListView,
    UserAdminPasswordResetView,
)
from apps.api.permission_views import (
    DelegatedAdminGrantRevokeView,
    DelegatedAdminGrantView,
    ResourceGrantRevokeView,
    ResourceGrantView,
)
from apps.api.workflow_builder_views import (
    WorkflowBuilderDetailView,
    WorkflowBuilderView,
    WorkflowPreviewView,
)
from apps.api.cloud_storage_views import CloudStorageConnectionView, CloudStorageSyncView
from apps.api.chat_notification_views import ChatNotificationChannelView, ChatNotificationTestView
from apps.api.compliance_views import ComplianceSummaryView, DataSubjectExportDetailView, DataSubjectExportView, LegalHoldReleaseView, LegalHoldView, RetentionPolicyView
from apps.api.organization_views import OrganizationMembershipView
from apps.api.ai_governance_views import AIEvaluationFeedbackView, AIEvaluationRunView, AIModelConfigView, AIModelDriftView, AIPromptTemplateView
from apps.api.signature_provider_views import SignatureProviderConfigView, SignatureProviderEnvelopeView
from apps.api.billing_views import BillingPlanView, BillingSubscriptionView, BillingUsageView
from apps.api.service_account_views import ServiceAccountKeyView, ServiceAccountView
from apps.api.automation_views import AutomationExecutionView, AutomationRuleView
from apps.api.evidence_pack_views import AttestationScheduleView, EvidencePackView
from apps.api.workflow_builder_views import WorkflowPublishView, WorkflowRevisionView, WorkflowRollbackView
from apps.api.policy_rule_views import AccessPolicyView
from apps.api.document_security_views import DocumentDLPScanView, DocumentSecurityPolicyView
from apps.api.semantic_search_views import SemanticSearchAPIView, SearchAlertDetailView, SearchAlertView
from apps.api.accounting_views import AccountingIntegrationSyncView, AccountingIntegrationView
from apps.api.data_migration_views import DataMigrationDetailView, DataMigrationRestoreView, DataMigrationView
from apps.api.tenant_key_views import TenantEncryptionKeyView
from apps.api.platform_views import OrganizationFeatureFlagView, OrganizationPlatformSettingsView
from apps.api.invitation_views import OrganizationInvitationView


urlpatterns = [
    path("organizations/memberships/", OrganizationMembershipView.as_view(), name="organization-memberships"),
    path("ai-governance/prompts/", AIPromptTemplateView.as_view(), name="ai-governance-prompts"),
    path("ai-governance/models/", AIModelConfigView.as_view(), name="ai-governance-models"),
    path("ai-governance/evaluations/", AIEvaluationRunView.as_view(), name="ai-governance-evaluations"),
    path("ai-governance/evaluations/<int:pk>/feedback/", AIEvaluationFeedbackView.as_view(), name="ai-governance-evaluation-feedback"),
    path("ai-governance/drift/", AIModelDriftView.as_view(), name="ai-governance-drift"),
    path("signatures/providers/", SignatureProviderConfigView.as_view(), name="signature-provider-configs"),
    path("requests/<int:pk>/signature/provider/", SignatureProviderEnvelopeView.as_view(), name="signature-provider-envelope"),
    path("billing/plans/", BillingPlanView.as_view(), name="billing-plans"),
    path("billing/subscription/", BillingSubscriptionView.as_view(), name="billing-subscription"),
    path("billing/usage/", BillingUsageView.as_view(), name="billing-usage"),
    path("service-accounts/", ServiceAccountView.as_view(), name="service-account-list"),
    path("service-accounts/<int:account_pk>/keys/", ServiceAccountKeyView.as_view(), name="service-account-keys"),
    path("automation/rules/", AutomationRuleView.as_view(), name="automation-rules"),
    path("automation/executions/", AutomationExecutionView.as_view(), name="automation-executions"),
    path("compliance/evidence-packs/", EvidencePackView.as_view(), name="compliance-evidence-packs"),
    path("compliance/attestations/", AttestationScheduleView.as_view(), name="compliance-attestation-schedules"),
    path("workflows/manage/<int:pk>/revisions/", WorkflowRevisionView.as_view(), name="workflow-revisions"),
    path("workflows/manage/<int:pk>/publish/", WorkflowPublishView.as_view(), name="workflow-publish"),
    path("workflows/manage/<int:pk>/rollback/", WorkflowRollbackView.as_view(), name="workflow-rollback"),
    path("permissions/policies/", AccessPolicyView.as_view(), name="access-policies"),
    path("documents/security-policy/", DocumentSecurityPolicyView.as_view(), name="document-security-policy"),
    path("documents/<int:attachment_pk>/dlp-scan/", DocumentDLPScanView.as_view(), name="document-dlp-scan"),
    path("search/semantic/", SemanticSearchAPIView.as_view(), name="semantic-search"),
    path("search/alerts/", SearchAlertView.as_view(), name="search-alert-list"),
    path("search/alerts/<int:pk>/", SearchAlertDetailView.as_view(), name="search-alert-detail"),
    path("integrations/accounting/", AccountingIntegrationView.as_view(), name="accounting-integrations"),
    path("integrations/accounting/<int:pk>/sync/", AccountingIntegrationSyncView.as_view(), name="accounting-integration-sync"),
    path("data/migrations/", DataMigrationView.as_view(), name="data-migration-list"),
    path("data/migrations/<int:pk>/", DataMigrationDetailView.as_view(), name="data-migration-detail"),
    path("data/migrations/<int:pk>/restore/", DataMigrationRestoreView.as_view(), name="data-migration-restore"),
    path("security/encryption-keys/", TenantEncryptionKeyView.as_view(), name="tenant-encryption-keys"),
    path("platform/feature-flags/", OrganizationFeatureFlagView.as_view(), name="organization-feature-flags"),
    path("platform/settings/", OrganizationPlatformSettingsView.as_view(), name="organization-platform-settings"),
    path("profile/", CurrentProfileView.as_view(), name="current-profile"),
    path("profile/contact/", CurrentProfileUpdateView.as_view(), name="current-profile-update"),
    path("search/", GlobalSearchAPIView.as_view(), name="global-search"),
    path("search/suggestions/", RequestSearchSuggestionsView.as_view(), name="request-search-suggestions"),
    path("search/saved-filters/", SavedSearchFilterView.as_view(), name="saved-search-filter-list"),
    path("search/saved-filters/<int:pk>/", SavedSearchFilterDetailView.as_view(), name="saved-search-filter-detail"),
    path("ai-review/queue/", AIReviewQueueView.as_view(), name="ai-review-queue"),
    path("ai-review/<int:attachment_pk>/decision/", AIReviewDecisionView.as_view(), name="ai-review-decision"),
    path("identity/providers/", IdentityProviderConfigView.as_view(), name="identity-provider-config"),
    path("identity/scim-tokens/", SCIMTokenView.as_view(), name="scim-token-list"),
    path("users/", UserAdminListView.as_view(), name="user-admin-list"),
    path("invitations/", OrganizationInvitationView.as_view(), name="organization-invitations"),
    path("users/<int:pk>/", UserAdminDetailView.as_view(), name="user-admin-detail"),
    path(
        "users/<int:pk>/reset-password/",
        UserAdminPasswordResetView.as_view(),
        name="user-admin-reset-password",
    ),
    path("permissions/grants/", ResourceGrantView.as_view(), name="resource-grant-list"),
    path("permissions/grants/<int:pk>/revoke/", ResourceGrantRevokeView.as_view(), name="resource-grant-revoke"),
    path("permissions/delegated-admins/", DelegatedAdminGrantView.as_view(), name="delegated-admin-list"),
    path("permissions/delegated-admins/<int:pk>/revoke/", DelegatedAdminGrantRevokeView.as_view(), name="delegated-admin-revoke"),
    path("workflows/manage/", WorkflowBuilderView.as_view(), name="workflow-builder"),
    path("workflows/manage/<int:pk>/", WorkflowBuilderDetailView.as_view(), name="workflow-builder-detail"),
    path("workflows/manage/<int:pk>/preview/", WorkflowPreviewView.as_view(), name="workflow-preview"),
    path("integrations/storage/", CloudStorageConnectionView.as_view(), name="cloud-storage-connections"),
    path("integrations/storage/<int:pk>/sync/", CloudStorageSyncView.as_view(), name="cloud-storage-sync"),
    path("integrations/chat/", ChatNotificationChannelView.as_view(), name="chat-notification-channels"),
    path("integrations/chat/<int:pk>/test/", ChatNotificationTestView.as_view(), name="chat-notification-test"),
    path("compliance/legal-holds/", LegalHoldView.as_view(), name="legal-hold-list"),
    path("compliance/legal-holds/<int:pk>/release/", LegalHoldReleaseView.as_view(), name="legal-hold-release"),
    path("compliance/dsar/", DataSubjectExportView.as_view(), name="dsar-export-list"),
    path("compliance/dsar/<int:pk>/", DataSubjectExportDetailView.as_view(), name="dsar-export-detail"),
    path("compliance/summary/", ComplianceSummaryView.as_view(), name="compliance-summary"),
    path("compliance/retention/", RetentionPolicyView.as_view(), name="compliance-retention"),
    path("audit-logs/", AuditFeedView.as_view(), name="audit-feed"),
    path("audit-logs/export/", AuditExportView.as_view(), name="audit-export"),
    path("audit-logs/verify/", AuditChainVerificationView.as_view(), name="audit-verify"),
    path("templates/", RequestTemplateListView.as_view(), name="request-template-list"),
    path("templates/<int:pk>/", RequestTemplateDetailView.as_view(), name="request-template-detail"),
    path("templates/<int:pk>/use/", RequestTemplateUseView.as_view(), name="request-template-use"),
    path("requests/<int:pk>/audit/", RequestAuditHistoryView.as_view(), name="request-audit-history"),
    path("requests/<int:pk>/discussion/", RequestDiscussionListView.as_view(), name="request-discussion-list"),
    path("requests/<int:pk>/discussion/comments/", RequestDiscussionCreateView.as_view(), name="request-discussion-create"),
    path("requests/<int:pk>/discussion/<int:comment_pk>/replies/", RequestDiscussionReplyView.as_view(), name="request-discussion-replies"),
    path("requests/<int:pk>/discussion/<int:comment_pk>/delete/", RequestDiscussionDeleteView.as_view(), name="request-discussion-delete"),
    path("delegations/", DelegationListAPIView.as_view(), name="delegation-list-api"),
    path("delegations/create/", DelegationCreateAPIView.as_view(), name="delegation-create-api"),
    path("delegations/<int:pk>/deactivate/", DelegationDeactivateAPIView.as_view(), name="delegation-deactivate-api"),
    path("delegation-candidates/", DelegationCandidatesAPIView.as_view(), name="delegation-candidates-api"),
    path("policies/", PolicyCatalogAPIView.as_view(), name="policy-catalog-api"),
    path("policy-evaluations/", PolicyEvaluationHistoryAPIView.as_view(), name="policy-evaluations-api"),
    path("policies/simulate/", PolicySimulationAPIView.as_view(), name="policy-simulation-api"),
    path("requests/<int:pk>/watchers/", RequestWatchersAPIView.as_view(), name="request-watchers-api"),
    path("requests/<int:pk>/watch/preferences/", RequestWatchPreferencesAPIView.as_view(), name="request-watch-preferences-api"),
    path("requests/<int:pk>/certificate/", RequestCertificateMetadataAPIView.as_view(), name="request-certificate-metadata"),
    path("requests/<int:pk>/certificate.pdf/", RequestCertificateDownloadAPIView.as_view(), name="request-certificate-download"),
    path("requests/<int:pk>/signature/", SignatureWorkflowView.as_view(), name="request-signature"),
    path(
        "requests/<int:pk>/signature/<str:action>/",
        SignatureActionView.as_view(),
        name="request-signature-action",
    ),
    path("webhooks/", WebhookEndpointListView.as_view(), name="webhook-list"),
    path("webhooks/<int:pk>/", WebhookEndpointDetailView.as_view(), name="webhook-detail"),
    path("webhooks/deliveries/", WebhookDeliveryListView.as_view(), name="webhook-deliveries"),
    path(
        "webhooks/deliveries/<int:pk>/replay/",
        WebhookDeliveryReplayView.as_view(),
        name="webhook-delivery-replay",
    ),
]
