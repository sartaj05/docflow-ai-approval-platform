from django.test import TestCase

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
