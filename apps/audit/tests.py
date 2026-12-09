from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.organizations.models import Organization
from apps.audit.models import AuditAction, AuditLog, verify_audit_chain


class AuditChainTests(TestCase):
    def test_new_entries_form_a_verifiable_chain(self):
        first = AuditLog.objects.create(
            action=AuditAction.CREATED,
            model_name="DocumentRequest",
            message="Created",
        )
        second = AuditLog.objects.create(
            action=AuditAction.UPDATED,
            model_name="DocumentRequest",
            message="Updated",
        )

        self.assertEqual(second.previous_hash, first.event_hash)
        self.assertIsNone(verify_audit_chain(AuditLog.objects.all()))

    def test_modified_entry_is_detected(self):
        entry = AuditLog.objects.create(
            action=AuditAction.CREATED,
            model_name="DocumentRequest",
            message="Created",
        )
        AuditLog.objects.filter(pk=entry.pk).update(message="Tampered")

        self.assertEqual(verify_audit_chain(AuditLog.objects.all()).pk, entry.pk)

    def test_api_reports_chain_integrity_and_hashes(self):
        organization = Organization.objects.create(
            name="Audit API Org",
            email="audit-api@example.com",
        )
        user = User.objects.create_user(
            username="audit-api-admin",
            email="audit-api-admin@example.com",
            password="Audit-password-42!",
        )
        user.profile.organization = organization
        user.profile.role = UserRole.ORG_ADMIN
        user.profile.save(update_fields=["organization", "role", "updated_at"])
        AuditLog.objects.create(
            organization=organization,
            user=user,
            action=AuditAction.CREATED,
            model_name="DocumentRequest",
            message="Created",
        )
        self.client.force_login(user)

        response = self.client.get("/api/v1/audit-logs/verify/")
        self.assertEqual(response.status_code, 200)
        self.assertTrue(response.json()["valid"])
        feed = self.client.get("/api/v1/audit-logs/")
        self.assertEqual(feed.status_code, 200)
        self.assertTrue(feed.json()["results"][0]["event_hash"])
