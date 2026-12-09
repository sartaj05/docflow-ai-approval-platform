from django.test import TestCase
from django.utils import timezone

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest, RequestStatus
from apps.organizations.models import Organization
from apps.reports.models import ApprovalCertificateSignature, ElectronicSignatureRequest


class ElectronicSignatureWorkflowTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Signature Org",
            email="signature@example.com",
        )
        self.requester = self._user("requester", UserRole.STAFF)
        self.signer = self._user("signer", UserRole.APPROVER)
        self.document_request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.requester,
            title="Approved signature request",
            status=RequestStatus.APPROVED,
            approved_at=timezone.now(),
        )

    def _user(self, username, role):
        user = User.objects.create_user(
            username=username,
            email=f"{username}@example.com",
            password="test-password",
        )
        user.profile.organization = self.organization
        user.profile.role = role
        user.profile.save()
        return user

    def test_request_sign_and_read_electronic_signature(self):
        self.client.force_login(self.requester)
        response = self.client.post(
            f"/api/v1/requests/{self.document_request.pk}/signature/",
            {"signer_id": self.signer.pk},
            content_type="application/json",
        )

        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.json()["status"], "PENDING")

        self.client.force_login(self.signer)
        response = self.client.post(
            f"/api/v1/requests/{self.document_request.pk}/signature/sign/",
            {"consent": True, "consent_text": "I approve this document."},
            content_type="application/json",
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "SIGNED")
        signature = ElectronicSignatureRequest.objects.get(
            document_request=self.document_request
        )
        self.assertTrue(signature.signature_hash)
        self.assertTrue(
            ApprovalCertificateSignature.objects.filter(
                document_request=self.document_request,
                signed_by=self.signer,
            ).exists()
        )

        response = self.client.get(
            f"/api/v1/requests/{self.document_request.pk}/signature/"
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["status"], "SIGNED")

    def test_sign_requires_explicit_consent(self):
        self.client.force_login(self.requester)
        self.client.post(
            f"/api/v1/requests/{self.document_request.pk}/signature/",
            {"signer_id": self.signer.pk},
            content_type="application/json",
        )
        self.client.force_login(self.signer)

        response = self.client.post(
            f"/api/v1/requests/{self.document_request.pk}/signature/sign/",
            {"consent": False},
            content_type="application/json",
        )

        self.assertEqual(response.status_code, 400)
        self.assertEqual(
            ElectronicSignatureRequest.objects.get(
                document_request=self.document_request
            ).status,
            "PENDING",
        )
