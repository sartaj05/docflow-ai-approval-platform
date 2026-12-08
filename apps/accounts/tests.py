from django.test import TestCase

from apps.accounts.models import SCIMToken, User
from apps.organizations.models import Organization


class SCIMTokenTests(TestCase):
    def test_token_is_stored_as_hash_and_authenticates(self):
        organization = Organization.objects.create(name="Identity Org", email="identity@example.com")
        user = User.objects.create_user(
            username="identity-admin",
            email="identity-admin@example.com",
            password="test-password",
        )
        token, raw_token = SCIMToken.issue(
            organization=organization,
            name="Provisioning",
            created_by=user,
        )

        self.assertNotEqual(token.token_hash, raw_token)
        self.assertEqual(SCIMToken.authenticate(raw_token, organization.pk).pk, token.pk)
