import tempfile
from io import BytesIO
from unittest.mock import patch
from types import SimpleNamespace

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase, override_settings
from django.utils import timezone
from django.urls import reverse

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest, RequestStatus
from apps.documents.models import (
    AIReviewStatus,
    DocumentAttachment,
    DocumentBundle,
    DocumentRetentionPolicy,
    VirusScanStatus,
)
from apps.documents.forms import DocumentAttachmentUploadForm, DocumentReplaceForm
from apps.documents.services.document_processor import process_document_file
from apps.documents.services.ocr_service import get_ocr_language
from apps.documents.services.translation import translate_document_text
from apps.documents.services.antivirus import MalwareDetectedError, scan_attachment
from apps.documents.services.storage import local_file_path
from apps.documents.services.word_extractor import (
    extract_text_from_doc,
    extract_text_from_docx,
)
from apps.documents.tasks import (
    process_document_attachment_task,
    queue_document_processing,
    cleanup_document_retention_task,
)
from apps.organizations.models import Organization


@override_settings(MEDIA_ROOT=tempfile.gettempdir())
class ProtectedDocumentDownloadTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Primary Organization",
            email="primary@example.com",
        )
        self.other_organization = Organization.objects.create(
            name="Other Organization",
            email="other@example.com",
        )
        self.user = User.objects.create_user(
            username="primary-user",
            email="primary@example.com",
            password="test-password",
        )
        self.user.profile.organization = self.organization
        self.user.profile.role = UserRole.STAFF
        self.user.profile.save()

        self.other_user = User.objects.create_user(
            username="other-user",
            email="other@example.com",
            password="test-password",
        )
        self.other_user.profile.organization = self.other_organization
        self.other_user.profile.role = UserRole.STAFF
        self.other_user.profile.save()

        self.document_request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.user,
            title="Private request",
        )
        self.attachment = DocumentAttachment.objects.create(
            request=self.document_request,
            uploaded_by=self.user,
            file=SimpleUploadedFile(
                "private.txt",
                b"private document contents",
                content_type="text/plain",
            ),
            original_filename="private.txt",
            file_type="txt",
            file_size=25,
            virus_scan_status=VirusScanStatus.CLEAN,
        )

    def tearDown(self):
        if self.attachment.file:
            self.attachment.file.delete(save=False)

    def test_creator_can_download_attachment(self):
        self.client.force_login(self.user)

        response = self.client.get(
            reverse("documents:attachment_download", args=[self.attachment.pk])
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(b"".join(response.streaming_content), b"private document contents")
        self.assertIn("attachment", response["Content-Disposition"])

    def test_other_organization_cannot_download_attachment(self):
        self.client.force_login(self.other_user)

        response = self.client.get(
            reverse("documents:attachment_download", args=[self.attachment.pk])
        )

        self.assertEqual(response.status_code, 404)

    def test_unscanned_attachment_cannot_be_downloaded(self):
        self.attachment.virus_scan_status = VirusScanStatus.PENDING
        self.attachment.save(update_fields=["virus_scan_status"])
        self.client.force_login(self.user)

        response = self.client.get(
            reverse("documents:attachment_download", args=[self.attachment.pk])
        )

        self.assertEqual(response.status_code, 404)

    @patch("apps.documents.tasks.process_document_attachment_task.delay")
    def test_processing_is_queued_without_running_in_request(self, delay):
        delay.return_value = SimpleNamespace(id="task-123")

        task = queue_document_processing(self.attachment.pk)

        self.assertEqual(task.id, "task-123")
        self.attachment.refresh_from_db()
        self.assertEqual(self.attachment.processing_status, "QUEUED")
        delay.assert_called_once_with(self.attachment.pk)

    @patch("apps.documents.tasks.process_document_file")
    def test_completed_attachment_processing_is_idempotent(self, process_file):
        self.attachment.processing_status = "COMPLETED"
        self.attachment.save(update_fields=["processing_status"])

        result = process_document_attachment_task.run(self.attachment.pk)

        self.assertTrue(result["success"])
        self.assertEqual(result["skipped"], "completed")
        process_file.assert_not_called()


class ImageOCRProcessingTests(TestCase):
    @patch("apps.documents.services.document_processor.run_ocr_for_file")
    def test_image_processing_uses_ocr_pipeline(self, run_ocr):
        run_ocr.return_value = {
            "success": True,
            "text": "Invoice total 1200",
            "confidence": 91.5,
        }

        result = process_document_file("/tmp/invoice.png", "invoice.png")

        self.assertEqual(result["text"], "Invoice total 1200")
        self.assertTrue(result["ocr_used"])
        self.assertEqual(result["ocr_confidence"], 91.5)
        self.assertEqual(result["ocr_status"], "SUCCESS")
        run_ocr.assert_called_once_with(
            file_path="/tmp/invoice.png",
            file_type="png",
        )


class WordDocumentProcessingTests(TestCase):
    @patch("apps.documents.services.word_extractor.Document")
    def test_docx_processing_extracts_paragraphs_and_tables(self, document_class):
        document_class.return_value = SimpleNamespace(
            paragraphs=[SimpleNamespace(text="Purchase request")],
            tables=[
                SimpleNamespace(
                    rows=[
                        SimpleNamespace(
                            cells=[
                                SimpleNamespace(text="Amount"),
                                SimpleNamespace(text="1200"),
                            ]
                        )
                    ]
                )
            ],
        )

        result = extract_text_from_docx("/tmp/request.docx")

        self.assertTrue(result["success"])
        self.assertIn("Purchase request", result["text"])
        self.assertIn("Amount | 1200", result["text"])

    @patch("apps.documents.services.word_extractor.subprocess.run")
    def test_doc_processing_uses_configured_legacy_extractor(self, run):
        run.return_value = SimpleNamespace(
            returncode=0,
            stdout="Legacy purchase request\nAmount: 1200\n",
            stderr="",
        )

        result = extract_text_from_doc("/tmp/request.doc")

        self.assertTrue(result["success"])
        self.assertEqual(result["text"], "Legacy purchase request\nAmount: 1200")
        run.assert_called_once()


class DocumentUploadValidationTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Upload Validation Org",
            email="upload-validation@example.com",
            allowed_file_extensions=".pdf,.png",
            max_upload_size_mb=1,
        )

    def test_browser_upload_rejects_mismatched_file_content(self):
        uploaded_file = SimpleUploadedFile(
            "invoice.pdf",
            b"not a pdf",
            content_type="application/pdf",
        )

        form = DocumentAttachmentUploadForm(
            data={},
            files={"files": [uploaded_file]},
            organization=self.organization,
        )

        self.assertFalse(form.is_valid())
        self.assertIn("does not match", str(form.errors))

    def test_replacement_form_applies_organization_limits(self):
        uploaded_file = SimpleUploadedFile(
            "notes.txt",
            b"not allowed",
            content_type="text/plain",
        )

        form = DocumentReplaceForm(
            data={},
            files={"file": uploaded_file},
            organization=self.organization,
        )

        self.assertFalse(form.is_valid())
        self.assertIn("Unsupported file type", str(form.errors))


@override_settings(CLAMAV_ENABLED=True)
class AntivirusScanTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Antivirus Org",
            email="antivirus@example.com",
        )
        self.request = DocumentRequest.objects.create(
            organization=self.organization,
            title="Scan request",
        )
        self.attachment = DocumentAttachment.objects.create(
            request=self.request,
            file=SimpleUploadedFile("scan.pdf", b"%PDF-test"),
            original_filename="scan.pdf",
            file_type="pdf",
            file_size=9,
        )

    @patch("apps.documents.services.antivirus.subprocess.run")
    def test_infected_file_is_quarantined(self, run):
        run.return_value = SimpleNamespace(
            returncode=1,
            stdout="scan.pdf: Malware FOUND",
            stderr="",
        )

        with self.assertRaises(MalwareDetectedError):
            scan_attachment(self.attachment)

        self.attachment.refresh_from_db()
        self.assertEqual(self.attachment.virus_scan_status, VirusScanStatus.INFECTED)


class DocumentRetentionTests(TestCase):
    def test_storage_adapter_materializes_remote_files_for_scanners(self):
        class RemoteFile:
            name = "approval_documents/remote.pdf"

            @property
            def path(self):
                raise NotImplementedError

            def open(self, _mode):
                return BytesIO(b"remote document")

        with local_file_path(RemoteFile()) as path:
            with open(path, "rb") as file_handle:
                self.assertEqual(file_handle.read(), b"remote document")

    def test_cleanup_purges_expired_terminal_document_bytes(self):
        organization = Organization.objects.create(
            name="Retention Org",
            email="retention@example.com",
        )
        request = DocumentRequest.objects.create(
            organization=organization,
            title="Expired request",
            status=RequestStatus.APPROVED,
        )
        attachment = DocumentAttachment.objects.create(
            request=request,
            file=SimpleUploadedFile("expired.pdf", b"%PDF-expired"),
            original_filename="expired.pdf",
            file_type="pdf",
            file_size=12,
            virus_scan_status=VirusScanStatus.CLEAN,
        )
        DocumentRetentionPolicy.objects.create(
            organization=organization,
            retention_days=1,
        )
        old = timezone.now() - timezone.timedelta(days=2)
        DocumentAttachment.objects.filter(pk=attachment.pk).update(created_at=old)

        result = cleanup_document_retention_task.run()

        attachment.refresh_from_db()
        self.assertEqual(result["retention"], 1)
        self.assertIsNotNone(attachment.storage_purged_at)
        self.assertFalse(attachment.file)

    def test_cleanup_purges_old_quarantined_bytes(self):
        organization = Organization.objects.create(
            name="Quarantine Org",
            email="quarantine@example.com",
        )
        request = DocumentRequest.objects.create(
            organization=organization,
            title="Quarantined request",
        )
        attachment = DocumentAttachment.objects.create(
            request=request,
            file=SimpleUploadedFile("infected.pdf", b"%PDF-infected"),
            original_filename="infected.pdf",
            file_type="pdf",
            file_size=13,
            virus_scan_status=VirusScanStatus.INFECTED,
            virus_scanned_at=timezone.now() - timezone.timedelta(days=31),
        )
        DocumentRetentionPolicy.objects.create(
            organization=organization,
            quarantine_retention_days=30,
        )

        result = cleanup_document_retention_task.run()

        attachment.refresh_from_db()
        self.assertEqual(result["quarantined"], 1)
        self.assertFalse(attachment.file)


class DocumentBundleTests(TestCase):
    def test_bundle_groups_attachments_for_one_request(self):
        organization = Organization.objects.create(
            name="Bundle Org",
            email="bundle@example.com",
        )
        document_request = DocumentRequest.objects.create(
            organization=organization,
            title="Bundled request",
        )
        bundle = DocumentBundle.objects.create(
            request=document_request,
            name="Supporting documents",
        )
        DocumentAttachment.objects.create(
            request=document_request,
            bundle=bundle,
            file=SimpleUploadedFile("one.pdf", b"%PDF-one"),
            original_filename="one.pdf",
            file_type="pdf",
            file_size=8,
        )

        self.assertEqual(bundle.attachment_count, 1)


class AIConfidenceReviewTests(TestCase):
    @override_settings(AI_REVIEW_CONFIDENCE_THRESHOLD=0.8)
    @patch("apps.documents.services.ai_processor.analyze_document_text")
    def test_low_confidence_result_enters_review_queue(self, analyze):
        organization = Organization.objects.create(
            name="AI Review Org",
            email="ai-review@example.com",
        )
        document_request = DocumentRequest.objects.create(
            organization=organization,
            title="AI review request",
        )
        attachment = DocumentAttachment.objects.create(
            request=document_request,
            file=SimpleUploadedFile("review.pdf", b"%PDF-review"),
            original_filename="review.pdf",
            file_type="pdf",
            file_size=11,
            extracted_text="Invoice amount 100",
        )
        analyze.return_value = {
            "summary": "Invoice",
            "category": "PURCHASE",
            "extracted_fields": {"amount": "100"},
            "risk_level": "MEDIUM",
            "risk_notes": "Needs review",
            "confidence": 0.4,
        }

        from apps.documents.services.ai_processor import process_attachment_with_ai

        result = process_attachment_with_ai(attachment=attachment)
        attachment.refresh_from_db()

        self.assertTrue(result["success"])
        self.assertEqual(attachment.ai_review_status, AIReviewStatus.PENDING)


class MultilingualOCRTests(TestCase):
    @override_settings(OCR_SUPPORTED_LANGUAGES=["eng", "hin"])
    def test_ocr_language_is_limited_to_supported_languages(self):
        self.assertEqual(get_ocr_language("eng+hin"), "eng+hin")
        self.assertEqual(get_ocr_language("fra"), "eng")

    @override_settings(TRANSLATION_ENABLED=False)
    def test_translation_is_optional_and_does_not_fail_processing(self):
        result = translate_document_text("hello", "hi")
        self.assertTrue(result["success"])
        self.assertEqual(result["status"], "NOT_REQUESTED")
