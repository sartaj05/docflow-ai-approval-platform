from datetime import timedelta

from django.test import TestCase
from django.utils import timezone

from apps.accounts.models import User, UserRole
from apps.approvals.models import ApprovalStep, ApprovalStepStatus, DocumentRequest
from apps.organizations.models import Organization


class SLAForecastTests(TestCase):
    def setUp(self):
        organization = Organization.objects.create(name="Forecast Org", email="forecast@example.com")
        self.admin = User.objects.create_user(username="forecast-admin", email="forecast-admin@example.com", password="test-password")
        self.admin.profile.organization = organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        request = DocumentRequest.objects.create(organization=organization, created_by=self.admin, title="Bottleneck request")
        ApprovalStep.objects.create(
            request=request, step_order=1, role_required="APPROVER", assigned_to=self.admin,
            status=ApprovalStepStatus.PENDING, is_current=True,
            due_at=timezone.now() - timedelta(hours=2), is_overdue=True,
        )
        self.client.force_login(self.admin)

    def test_forecast_reports_overdue_steps_and_bottleneck(self):
        response = self.client.get("/api/v1/reports/analytics/sla-forecast/?horizon_days=30")
        self.assertEqual(response.status_code, 200)
        payload = response.json()
        self.assertEqual(payload["current"]["overdue_steps"], 1)
        self.assertEqual(payload["forecast"]["predicted_breaches"], 1)
        self.assertEqual(payload["bottlenecks"][0]["role"], "ORG_ADMIN")
