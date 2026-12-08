from django.test import TestCase

from datetime import timedelta

from django.utils import timezone

from apps.approvals.models import (
    ApprovalStep,
    DocumentRequest,
    RequestStatus,
)
from apps.dashboard.services.analytics import (
    build_risk_trends,
    build_sla_analytics,
    build_turnaround_analytics,
)
from apps.organizations.models import Organization


class AdvancedAnalyticsTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Analytics Org",
            email="analytics@example.com",
        )
        now = timezone.now()
        self.request = DocumentRequest.objects.create(
            organization=self.organization,
            title="Completed request",
            status=RequestStatus.APPROVED,
            created_at=now - timedelta(hours=30),
            submitted_at=now - timedelta(hours=24),
            approved_at=now,
        )
        ApprovalStep.objects.create(
            request=self.request,
            step_order=1,
            role_required="APPROVER",
            is_overdue=True,
            escalated_at=now,
        )

    def test_turnaround_sla_and_risk_trends_are_available(self):
        queryset = DocumentRequest.objects.filter(organization=self.organization)

        turnaround = build_turnaround_analytics(queryset)
        sla = build_sla_analytics(queryset)
        risk_trends = build_risk_trends(queryset)

        self.assertEqual(turnaround["completed_count"], 1)
        self.assertEqual(turnaround["average_hours"], 24)
        self.assertEqual(sla["breached_steps"], 1)
        self.assertEqual(sla["escalated_steps"], 1)
        self.assertEqual(len(risk_trends["labels"]), 6)
