from datetime import timedelta

from django.test import TestCase
from django.utils import timezone

from apps.accounts.models import User
from apps.approvals.models import ApprovalStep, DocumentRequest
from apps.organizations.models import Organization


class ApprovalStepSLAPropertyTests(TestCase):
    def test_overdue_hours_remains_on_approval_step(self):
        organization = Organization.objects.create(name="SLA Property Org", email="sla-property@example.com")
        request = DocumentRequest.objects.create(organization=organization, title="SLA property")
        step = ApprovalStep.objects.create(
            request=request,
            step_order=1,
            role_required="APPROVER",
            due_at=timezone.now() - timedelta(hours=2),
        )
        self.assertGreaterEqual(step.overdue_hours, 1.9)
