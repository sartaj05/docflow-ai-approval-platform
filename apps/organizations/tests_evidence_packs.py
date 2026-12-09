from datetime import timedelta

from django.test import TestCase
from django.utils import timezone

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.organizations.models import (
    ComplianceAttestationSchedule,
    ComplianceEvidencePack,
    Organization,
)
from apps.organizations.services.evidence_packs import build_evidence_pack, run_due_attestations


class ComplianceEvidencePackTests(TestCase):
    def test_pack_contains_period_evidence_and_stable_checksum(self):
        organization = Organization.objects.create(name="Evidence Org", email="evidence@example.com")
        user = User.objects.create_user(
            username="evidence-admin",
            email="evidence-admin@example.com",
            password="password-123",
        )
        user.profile.organization = organization
        user.profile.role = UserRole.ORG_ADMIN
        user.profile.save()
        DocumentRequest.objects.create(
            organization=organization,
            created_by=user,
            title="Evidence request",
        )
        pack = build_evidence_pack(
            organization=organization,
            period_start=timezone.localdate() - timedelta(days=1),
            period_end=timezone.localdate(),
            generated_by=user,
        )
        self.assertEqual(pack.status, ComplianceEvidencePack.Status.GENERATED)
        self.assertTrue(pack.checksum)
        self.assertEqual(pack.evidence["requests"]["total"], 1)

    def test_due_attestation_generates_pack_and_moves_next_run(self):
        organization = Organization.objects.create(name="Schedule Org", email="schedule@example.com")
        schedule = ComplianceAttestationSchedule.objects.create(
            organization=organization,
            name="Monthly attestation",
            cadence=ComplianceAttestationSchedule.Cadence.MONTHLY,
            next_run_at=timezone.now() - timedelta(minutes=1),
        )
        result = run_due_attestations()
        schedule.refresh_from_db()
        self.assertEqual(result["generated"], 1)
        self.assertEqual(schedule.last_status, ComplianceEvidencePack.Status.GENERATED)
        self.assertTrue(schedule.next_run_at > timezone.now())
        self.assertEqual(ComplianceEvidencePack.objects.filter(organization=organization).count(), 1)
