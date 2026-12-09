from unittest.mock import patch

from django.test import TestCase, override_settings

from apps.accounts.models import IdentityProvider, User, UserRole
from apps.organizations.models import Organization


@override_settings(
    SSO_ENABLED=True,
    SSO_ALLOWED_REDIRECT_URIS=("docflow://auth/callback",),
)
class OIDCStartTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="OIDC Org",
            email="oidc@example.com",
        )
        self.admin = User.objects.create_user(
            username="oidc-admin",
            email="oidc-admin@example.com",
            password="Admin-password-42!",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        self.provider = IdentityProvider.objects.create(
            organization=self.organization,
            name="Example OIDC",
            issuer_url="https://idp.example.com",
            client_id="docflow-client",
            client_secret="secret",
        )

    @patch("apps.api.oidc_views._discovery")
    def test_start_returns_signed_authorization_url_without_authentication(self, discovery):
        discovery.return_value = {
            "authorization_endpoint": "https://idp.example.com/authorize",
        }
        response = self.client.get(
            f"/api/v1/auth/sso/{self.provider.pk}/start/?redirect_uri=docflow%3A%2F%2Fauth%2Fcallback"
        )

        self.assertEqual(response.status_code, 200)
        self.assertIn("authorization_url", response.json())
        self.assertIn("state=", response.json()["authorization_url"])

    def test_start_rejects_unregistered_redirect_uri(self):
        response = self.client.get(
            f"/api/v1/auth/sso/{self.provider.pk}/start/?redirect_uri=https%3A%2F%2Fevil.example"
        )

        self.assertEqual(response.status_code, 400)
