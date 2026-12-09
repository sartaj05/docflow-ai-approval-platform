from unittest.mock import Mock, patch

from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.api.models import IdempotencyKey
from apps.integrations.models import CloudStorageConnection, CloudStorageProvider
from apps.organizations.models import Organization


class CloudStorageSyncTests(TestCase):
    def setUp(self):
        organization = Organization.objects.create(name="Cloud Org", email="cloud@example.com")
        self.admin = User.objects.create_user(username="cloud-admin", email="cloud-admin@example.com", password="test-password")
        self.admin.profile.organization = organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        self.connection = CloudStorageConnection.objects.create(
            organization=organization, created_by=self.admin, name="Drive",
            provider=CloudStorageProvider.GOOGLE_DRIVE, access_token="secret-token",
        )
        self.client.force_login(self.admin)

    @patch("apps.integrations.services.cloud_storage.requests.get")
    def test_google_drive_sync_persists_inventory_without_exposing_token(self, get):
        get.return_value = Mock(status_code=200, json=lambda: {"files": [{"id": "file-1", "name": "policy.pdf", "mimeType": "application/pdf", "webViewLink": "https://drive.google.com/file-1", "size": "12"}]})
        response = self.client.post(f"/api/v1/integrations/storage/{self.connection.pk}/sync/", {}, content_type="application/json")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["items_seen"], 1)
        self.connection.refresh_from_db()
        self.assertNotEqual(self.connection.access_token, "secret-token")
        self.assertEqual(self.connection.items.count(), 1)
        get.assert_called_once()
