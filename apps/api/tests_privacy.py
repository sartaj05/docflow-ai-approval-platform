from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.documents.models import DocumentAttachment, DocumentPrivacyScan
from apps.organizations.models import Organization


class DocumentPrivacyTests(TestCase):
    def setUp(self):
        organization = Organization.objects.create(name="Privacy Org", email="privacy@example.com")
        self.user = User.objects.create_user(username="privacy-user", email="privacy@example.com", password="test-password")
        self.user.profile.organization = organization
        self.user.profile.role = UserRole.ORG_ADMIN
        self.user.profile.save(update_fields=["organization", "role", "updated_at"])
        request = DocumentRequest.objects.create(organization=organization, created_by=self.user, title="Private document")
        self.attachment = DocumentAttachment.objects.create(
            request=request, uploaded_by=self.user, original_filename="private.pdf",
            file_type="pdf", file_size=100,
            extracted_text="Contact jane@example.com or +91 98765 43210. Card 4111 1111 1111 1111.",
        )
        self.client.force_login(self.user)

    def test_scan_masks_pii_and_does_not_store_original_values_in_findings(self):
        response = self.client.post(f"/api/v1/attachments/{self.attachment.pk}/privacy-scan/", {}, content_type="application/json")
        self.assertEqual(response.status_code, 200)
        payload = response.json()
        self.assertGreaterEqual(payload["finding_count"], 3)
        self.assertNotIn("jane@example.com", payload["findings"][0].values())
        self.assertIn("[REDACTED:EMAIL]", payload["redacted_text"])
        self.assertTrue(DocumentPrivacyScan.objects.filter(attachment=self.attachment).exists())
