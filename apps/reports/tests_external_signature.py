from unittest.mock import Mock, patch

from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest, RequestStatus
from apps.organizations.models import Organization
from apps.reports.models import (
    ElectronicSignatureRequest,
    ExternalSignatureEnvelope,
    SignatureProviderConfig,
)
from apps.reports.services.external_signature import send_signature_envelope


class ExternalSignatureProviderTests(TestCase):
    def test_docusign_style_response_creates_provider_envelope(self):
        organization = Organization.objects.create(
            name="Signature Org",
            email="signature@example.com",
        )
        user = User.objects.create_user(
            username="signature-user",
            email="signature-user@example.com",
            password="password-123",
        )
        user.profile.organization = organization
        user.profile.role = UserRole.ORG_ADMIN
        user.profile.save()
        request = DocumentRequest.objects.create(
            organization=organization,
            created_by=user,
            title="Sign this",
            status=RequestStatus.APPROVED,
        )
        signature = ElectronicSignatureRequest.objects.create(
            document_request=request,
            signer=user,
            requested_by=user,
        )
        config = SignatureProviderConfig.objects.create(
            organization=organization,
            provider=SignatureProviderConfig.Provider.DOCUSIGN,
            name="Primary DocuSign",
            api_base_url="https://demo.docusign.net",
            account_id="account-1",
            access_token="secret-token",
            created_by=user,
        )
        response = Mock()
        response.json.return_value = {
            "envelopeId": "env-123",
            "signingUrl": "https://sign.example/env-123",
        }
        response.raise_for_status.return_value = None
        with patch(
            "apps.reports.services.external_signature.requests.post",
            return_value=response,
        ):
            envelope = send_signature_envelope(
                signature_request=signature,
                provider_config=config,
            )
        self.assertEqual(envelope.external_id, "env-123")
        self.assertEqual(envelope.status, ExternalSignatureEnvelope.Status.SENT)
        self.assertTrue(config.access_token.startswith("enc:v1:"))
