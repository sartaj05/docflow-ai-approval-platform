from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.documents.models import DocumentAttachment, DocumentMetadata
from apps.organizations.models import Organization


class DocumentMetadataTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(name="Metadata Org", email="metadata@example.com")
        self.user = User.objects.create_user(username="metadata-user", email="metadata@example.com", password="test-password")
        self.user.profile.organization = self.organization
        self.user.profile.role = UserRole.ORG_ADMIN
        self.user.profile.save(update_fields=["organization", "role", "updated_at"])
        request = DocumentRequest.objects.create(organization=self.organization, created_by=self.user, title="Invoice")
        self.attachment = DocumentAttachment.objects.create(
            request=request, uploaded_by=self.user, original_filename="invoice.pdf",
            file_type="pdf", file_size=100, extracted_text="Invoice #INV-22 due 2026-12-31 total ₹1,250.00 contact billing@example.com",
        )
        self.client.force_login(self.user)

    def test_metadata_refresh_classifies_and_extracts_fields(self):
        response = self.client.post(f"/api/v1/attachments/{self.attachment.pk}/metadata/", {}, content_type="application/json")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["document_type"], "INVOICE")
        self.assertIn("billing@example.com", response.json()["fields"]["emails"])
        self.assertTrue(DocumentMetadata.objects.filter(attachment=self.attachment).exists())
