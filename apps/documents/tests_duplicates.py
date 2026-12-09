from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase

from apps.accounts.models import User
from apps.approvals.models import DocumentRequest
from apps.documents.models import DocumentAttachment, DocumentDuplicateMatch
from apps.documents.services.duplicate_detector import detect_duplicates
from apps.organizations.models import Organization


class DocumentDuplicateDetectionTests(TestCase):
    def test_exact_and_near_duplicate_documents_are_detected_within_tenant(self):
        organization = Organization.objects.create(
            name="Duplicate Org",
            email="duplicates@example.com",
        )
        user = User.objects.create_user(
            username="duplicate-user",
            email="duplicate@example.com",
            password="password-123",
        )
        user.profile.organization = organization
        user.profile.save()
        first_request = DocumentRequest.objects.create(
            organization=organization,
            created_by=user,
            title="First request",
        )
        second_request = DocumentRequest.objects.create(
            organization=organization,
            created_by=user,
            title="Second request",
        )
        first = DocumentAttachment.objects.create(
            request=first_request,
            uploaded_by=user,
            file=SimpleUploadedFile("first.pdf", b"%PDF same content"),
            original_filename="first.pdf",
            file_sha256="same-hash",
            extracted_text="Vendor agreement total amount 1000 due on Friday.",
        )
        second = DocumentAttachment.objects.create(
            request=second_request,
            uploaded_by=user,
            file=SimpleUploadedFile("second.pdf", b"%PDF other content"),
            original_filename="second.pdf",
            file_sha256="other-hash",
            extracted_text="Vendor agreement total amount 1000 due on Friday.",
        )
        matches = detect_duplicates(first)
        self.assertEqual(len(matches), 1)
        self.assertEqual(matches[0].match_type, DocumentDuplicateMatch.MatchType.NEAR)

        second.file_sha256 = "same-hash"
        second.save(update_fields=["file_sha256"])
        matches = detect_duplicates(first)
        self.assertEqual(matches[0].match_type, DocumentDuplicateMatch.MatchType.EXACT)
