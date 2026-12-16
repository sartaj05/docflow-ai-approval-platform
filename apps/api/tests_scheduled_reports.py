from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.organizations.models import Organization
from apps.reports.models import ReportDownloadLog, ScheduledReport, ScheduledReportExecution


class ScheduledReportApiTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Scheduled Report API Org",
            email="scheduled-api@example.com",
        )
        self.admin = User.objects.create_user(
            username="scheduled-api-admin",
            email="scheduled-api-admin@example.com",
            password="test-password",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save()
        self.client.force_login(self.admin)

    def test_admin_can_create_and_pause_scheduled_report(self):
        response = self.client.post(
            "/api/v1/reports/schedules/",
            {
                "name": "Daily high-risk report",
                "report_type": "ANALYTICS",
                "frequency": "DAILY",
                "recipient_emails": [self.admin.email],
                "filters": {"risk_level": "HIGH"},
            },
            content_type="application/json",
        )

        self.assertEqual(response.status_code, 201)
        report_id = response.json()["id"]
        self.assertTrue(
            ScheduledReport.objects.filter(
                pk=report_id,
                organization=self.organization,
                report_type="ANALYTICS",
            ).exists()
        )

        response = self.client.patch(
            f"/api/v1/reports/schedules/{report_id}/",
            {"is_active": False},
            content_type="application/json",
        )

        self.assertEqual(response.status_code, 200)
        self.assertFalse(response.json()["is_active"])

    def test_admin_can_read_persisted_execution_history(self):
        report = ScheduledReport.objects.create(
            organization=self.organization,
            created_by=self.admin,
            name="History report",
            recipient_emails=[self.admin.email],
        )
        execution = ScheduledReportExecution.objects.create(
            schedule=report,
            organization=self.organization,
            status=ScheduledReportExecution.Status.SENT,
            filename="history.csv",
            file_size=42,
            recipient_count=1,
        )

        response = self.client.get(
            f"/api/v1/reports/schedules/{report.pk}/executions/"
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()[0]["id"], execution.pk)
        self.assertEqual(response.json()[0]["filename"], "history.csv")

    def test_admin_can_read_report_download_history(self):
        download = ReportDownloadLog.objects.create(
            organization=self.organization,
            user=self.admin,
            report_type="REQUESTS",
            filename="requests.csv",
            file_size=128,
        )

        response = self.client.get("/api/v1/reports/download-history/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()[0]["id"], download.pk)
        self.assertEqual(response.json()[0]["report_type"], "REQUESTS")
