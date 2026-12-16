import tempfile

from django.core.exceptions import ValidationError
from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase, SimpleTestCase, override_settings

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.documents.models import (
    DocumentAttachment,
    DocumentDLPScan,
    DocumentSecurityPolicy,
    VirusScanStatus,
    validate_document_file_for_organization,
)
from apps.documents.services.antivirus import scan_document_file
from apps.documents.services.document_security import (
    download_restriction_reason,
    scan_attachment_for_dlp,
    watermark_text,
)
from apps.organizations.models import Organization


@override_settings(MEDIA_ROOT=tempfile.gettempdir())
class DocumentSecurityTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Security Org",
            email="security@example.com",
        )
        self.user = User.objects.create_user(
            username="security-user",
            email="security-user@example.com",
            password="test-password",
        )
        self.user.profile.organization = self.organization
        self.user.profile.role = UserRole.STAFF
        self.user.profile.save(update_fields=["organization", "role", "updated_at"])
        self.request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.user,
            title="Security request",
        )
        self.attachment = DocumentAttachment.objects.create(
            request=self.request,
            uploaded_by=self.user,
            file=SimpleUploadedFile("sensitive.txt", b"Email alice@example.com"),
            original_filename="sensitive.txt",
            file_type="txt",
            file_size=23,
            extracted_text="Email alice@example.com",
            virus_scan_status=VirusScanStatus.CLEAN,
        )

    def tearDown(self):
        if self.attachment.file:
            self.attachment.file.delete(save=False)

    def test_dlp_scan_finds_pii_and_policy_blocks_download(self):
        scan = scan_attachment_for_dlp(self.attachment, scanned_by=self.user)
        self.assertEqual(scan.status, DocumentDLPScan.Status.COMPLETED)
        self.assertEqual(scan.finding_count, 1)

        DocumentSecurityPolicy.objects.create(
            organization=self.organization,
            require_dlp_scan=True,
            block_download_on_dlp=True,
        )
        self.assertIn("DLP findings", download_restriction_reason(self.user, self.attachment))

    def test_role_restriction_and_watermark_template(self):
        DocumentSecurityPolicy.objects.create(
            organization=self.organization,
            allowed_download_roles=[UserRole.ORG_ADMIN],
            watermark_text="{organization} / {user} / {filename}",
        )
        self.assertIn("not permitted", download_restriction_reason(self.user, self.attachment))
        self.assertEqual(
            watermark_text(self.user, self.attachment),
            "Security Org / security-user / sensitive.txt",
        )

    def test_security_policy_and_dlp_api(self):
        self.client.force_login(self.user)
        policy_response = self.client.get("/api/v1/documents/security-policy/")
        self.assertEqual(policy_response.status_code, 200)
        self.assertTrue(policy_response.json()["watermark_enabled"])

        scan_response = self.client.post(
            f"/api/v1/documents/{self.attachment.pk}/dlp-scan/",
            content_type="application/json",
        )
        self.assertEqual(scan_response.status_code, 200)
        self.assertEqual(scan_response.json()["finding_count"], 1)


class DocumentUploadSecurityTests(SimpleTestCase):
    def test_rejects_declared_mime_type_that_does_not_match_extension(self):
        uploaded = SimpleUploadedFile(
            "contract.pdf",
            b"%PDF-1.7 test",
            content_type="image/png",
        )

        with self.assertRaises(ValidationError):
            validate_document_file_for_organization(uploaded)

    @override_settings(CLAMAV_ENABLED=False, REQUIRE_CLAMAV_SCAN=True)
    def test_required_antivirus_scan_fails_closed(self):
        result = scan_document_file("not-a-real-file")

        self.assertEqual(result["status"], VirusScanStatus.ERROR)
        self.assertIn("required", result["message"])
