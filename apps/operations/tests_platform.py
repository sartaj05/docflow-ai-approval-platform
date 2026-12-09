import tempfile
import zipfile
from pathlib import Path

from django.test import SimpleTestCase, TestCase, override_settings

from apps.dashboard.services.backup_export_service import verify_backup_file


class BackupVerificationTests(SimpleTestCase):
    def test_zip_backup_is_verified_without_mutation(self):
        with tempfile.TemporaryDirectory() as media_root:
            with override_settings(MEDIA_ROOT=media_root):
                backup_root = Path(media_root) / "backups"
                backup_root.mkdir(parents=True)
                backup_path = backup_root / "full_backup.zip"
                with zipfile.ZipFile(backup_path, "w") as archive:
                    archive.writestr("database.json", "[]")

                result = verify_backup_file(backup_path)

                self.assertTrue(result["valid"])
                self.assertEqual(result["member_count"], 1)
                self.assertTrue(backup_path.exists())


class DeepHealthEndpointTests(TestCase):
    def test_deep_health_contains_component_checks(self):
        response = self.client.get("/health/deep/")

        self.assertIn(response.status_code, {200, 503})
        payload = response.json()
        self.assertIn("checks", payload)
        self.assertTrue(any(item["name"] == "Database" for item in payload["checks"]))
