from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.organizations.models import DataMigrationJob, DataMigrationStatus, Organization


class DataMigrationTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(name="Migration Org", email="migration@example.com")
        self.admin = User.objects.create_user(
            username="migration-admin",
            email="migration-admin@example.com",
            password="password-123",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        self.request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.admin,
            title="Existing request",
            description="Exportable approval metadata",
        )

    def test_export_and_restore_are_tenant_scoped(self):
        self.client.force_login(self.admin)
        exported = self.client.post(
            "/api/v1/data/migrations/",
            {"kind": "EXPORT"},
            content_type="application/json",
        )
        self.assertEqual(exported.status_code, 201)
        self.assertEqual(exported.json()["status"], DataMigrationStatus.COMPLETED)
        artifact = exported.json()["artifact"]
        self.assertEqual(artifact["requests"][0]["title"], "Existing request")
        self.assertEqual(artifact["attachments"], [])
        self.assertTrue(exported.json()["checksum"])

        restored = self.client.post(
            f"/api/v1/data/migrations/{exported.json()['id']}/restore/",
            content_type="application/json",
        )
        self.assertEqual(restored.status_code, 201)
        self.assertEqual(restored.json()["kind"], "RESTORE")
        self.assertEqual(DocumentRequest.objects.filter(organization=self.organization).count(), 2)

    def test_import_dry_run_does_not_create_records(self):
        self.client.force_login(self.admin)
        response = self.client.post(
            "/api/v1/data/migrations/",
            {
                "kind": "IMPORT",
                "dry_run": True,
                "payload": {
                    "requests": [{"external_id": "legacy:1", "title": "Planned request"}],
                },
            },
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 201)
        self.assertEqual(response.json()["record_counts"]["requests"], 1)
        self.assertEqual(DocumentRequest.objects.filter(organization=self.organization).count(), 1)
        self.assertEqual(DataMigrationJob.objects.count(), 1)
