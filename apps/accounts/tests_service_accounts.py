from django.test import TestCase

from apps.accounts.models import APIKey, ServiceAccount, User, UserRole
from apps.organizations.models import Organization


class ServiceAccountAPIKeyTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Service Account Org",
            email="service-accounts@example.com",
        )
        self.admin = User.objects.create_user(
            username="service-account-admin",
            email="service-account-admin@example.com",
            password="password-123",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save()
        self.client.force_login(self.admin)

    def test_key_is_returned_once_and_scopes_are_enforced(self):
        response = self.client.post(
            "/api/v1/service-accounts/",
            data={"name": "Reporting bot", "scopes": ["requests.read"]},
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 201)
        raw_key = response.json()["api_key"]
        key = APIKey.objects.get(pk=response.json()["key_id"])
        self.assertNotEqual(raw_key, key.key_hash)
        self.assertTrue(key.has_scope("requests.read"))
        self.assertFalse(key.has_scope("requests.write"))

        authorized = self.client.get(
            "/api/v1/requests/",
            HTTP_X_API_KEY=raw_key,
        )
        self.assertEqual(authorized.status_code, 200)

        account = ServiceAccount.objects.get(pk=response.json()["id"])
        key2, raw_key2 = APIKey.issue(service_account=account, scopes=["documents.read"])
        denied = self.client.get(
            "/api/v1/requests/",
            HTTP_X_API_KEY=raw_key2,
        )
        self.assertEqual(denied.status_code, 403)

        revoked = self.client.delete(
            f"/api/v1/service-accounts/{account.pk}/keys/",
            data={"key_id": key2.pk},
            content_type="application/json",
        )
        self.assertEqual(revoked.status_code, 200)
