from datetime import timedelta

from django.test import TestCase
from django.utils import timezone

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest, RequestStatus
from apps.documents.models import DocumentAttachment, DocumentRetentionPolicy
from apps.documents.tasks import cleanup_document_retention_task
from apps.organizations.models import LegalHold, Organization


class ComplianceTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(name="Compliance Org", email="compliance@example.com")
        self.admin = User.objects.create_user(username="compliance-admin", email="compliance-admin@example.com", password="test-password")
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        self.request = DocumentRequest.objects.create(organization=self.organization, created_by=self.admin, title="Held request", status=RequestStatus.APPROVED)
        self.attachment = DocumentAttachment.objects.create(request=self.request, uploaded_by=self.admin, original_filename="held.pdf", file_type="pdf", file_size=10, virus_scan_status="CLEAN")
        DocumentRetentionPolicy.objects.create(organization=self.organization, retention_days=1)
        DocumentAttachment.objects.filter(pk=self.attachment.pk).update(created_at=timezone.now() - timedelta(days=4))
        self.client.force_login(self.admin)

    def test_legal_hold_blocks_retention_purge(self):
        LegalHold.objects.create(organization=self.organization, name="Litigation", reason="Preserve evidence", scope=LegalHold.Scope.REQUEST, document_request=self.request, created_by=self.admin)
        result = cleanup_document_retention_task()
        self.attachment.refresh_from_db()
        self.assertEqual(result["purged"], 0)
        self.assertIsNone(self.attachment.storage_purged_at)

    def test_dsar_export_contains_metadata_without_document_text(self):
        response = self.client.post("/api/v1/compliance/dsar/", {"user_id": self.admin.pk}, content_type="application/json")
        self.assertEqual(response.status_code, 201)
        payload = response.json()
        self.assertEqual(payload["status"], "COMPLETED")
        self.assertNotIn("extracted_text", payload["export_data"]["attachments"][0])
