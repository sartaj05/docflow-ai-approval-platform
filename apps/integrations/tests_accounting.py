from unittest.mock import Mock, patch

from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.integrations.crypto import ENCRYPTED_SECRET_PREFIX
from apps.integrations.models import AccountingIntegration, AccountingProvider, AccountingSyncJob, AccountingSyncStatus
from apps.integrations.services.accounting_connector import sync_document_request
from apps.organizations.models import Organization


class AccountingIntegrationTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(name="ERP Org", email="erp@example.com")
        self.admin = User.objects.create_user(
            username="erp-admin",
            email="erp-admin@example.com",
            password="password-123",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        self.request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.admin,
            title="ERP invoice approval",
            category="FINANCE",
        )
        self.integration = AccountingIntegration.objects.create(
            organization=self.organization,
            name="Finance ERP",
            provider=AccountingProvider.GENERIC,
            base_url="https://erp.example.com/api",
            access_token="erp-secret",
            created_by=self.admin,
        )

    def test_access_token_is_encrypted_and_sync_is_idempotent(self):
        self.assertTrue(self.integration.access_token.startswith(ENCRYPTED_SECRET_PREFIX))
        self.assertEqual(self.integration.get_access_token(), "erp-secret")
        response = Mock(status_code=201, text="", json=lambda: {"id": "ERP-42", "accepted": True})
        with patch("apps.integrations.services.accounting_connector.requests.post", return_value=response) as post:
            first = sync_document_request(self.integration, self.request)
            second = sync_document_request(self.integration, self.request)
        self.assertEqual(first.status, AccountingSyncStatus.SENT)
        self.assertEqual(first.external_id, "ERP-42")
        self.assertEqual(second.pk, first.pk)
        self.assertEqual(post.call_count, 1)
        self.assertEqual(AccountingSyncJob.objects.count(), 1)
        self.assertIn("X-DocFlow-Idempotency-Key", post.call_args.kwargs["headers"])

    def test_accounting_integration_and_sync_api(self):
        self.client.force_login(self.admin)
        created = self.client.post(
            "/api/v1/integrations/accounting/",
            {
                "name": "QuickBooks",
                "provider": "QUICKBOOKS",
                "base_url": "https://quickbooks.example.com/v1",
                "access_token": "qb-secret",
            },
            content_type="application/json",
        )
        self.assertEqual(created.status_code, 201)
        self.assertTrue(created.json()["access_token_configured"])
        with patch(
            "apps.integrations.services.accounting_connector.requests.post",
            return_value=Mock(status_code=200, text="", json=lambda: {"external_id": "QB-1"}),
        ):
            synced = self.client.post(
                f"/api/v1/integrations/accounting/{created.json()['id']}/sync/",
                {"request_id": self.request.pk},
                content_type="application/json",
            )
        self.assertEqual(synced.status_code, 200)
        self.assertEqual(synced.json()["external_id"], "QB-1")
