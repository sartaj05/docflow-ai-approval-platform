from datetime import timedelta

from django.core import mail
from django.test import TestCase, override_settings
from django.utils import timezone

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.organizations.models import Organization
from apps.reports.models import ScheduledReport, ScheduledReportExecution
from apps.reports.services.scheduled_reports import (
    advance_schedule,
    run_due_scheduled_reports,
)


@override_settings(EMAIL_BACKEND="django.core.mail.backends.locmem.EmailBackend")
class ScheduledReportTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Scheduled Reports Org",
            email="scheduled-reports@example.com",
        )
        self.admin = User.objects.create_user(
            username="report-admin",
            email="report-admin@example.com",
            password="test-password",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save()
        DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.admin,
            title="Scheduled report request",
        )

    def test_due_report_is_emailed_with_csv_attachment_and_rescheduled(self):
        now = timezone.now()
        schedule = ScheduledReport.objects.create(
            organization=self.organization,
            created_by=self.admin,
            name="Weekly requests",
            frequency=ScheduledReport.Frequency.WEEKLY,
            recipient_emails=[self.admin.email],
            next_run_at=now - timedelta(minutes=5),
        )

        summary = run_due_scheduled_reports(now=now)

        self.assertEqual(summary, {"checked": 1, "sent": 1, "failed": 0})
        schedule.refresh_from_db()
        self.assertEqual(schedule.last_status, "SENT")
        self.assertGreater(schedule.next_run_at, now)
        self.assertEqual(len(mail.outbox), 1)
        self.assertEqual(mail.outbox[0].to, [self.admin.email])
        self.assertEqual(mail.outbox[0].attachments[0][0], "approval_requests_report.csv")
        execution = ScheduledReportExecution.objects.get(schedule=schedule)
        self.assertEqual(execution.status, ScheduledReportExecution.Status.SENT)
        self.assertEqual(execution.recipient_count, 1)
        self.assertEqual(execution.filename, "approval_requests_report.csv")

    def test_monthly_schedule_handles_short_months(self):
        current = timezone.make_aware(timezone.datetime(2027, 1, 31, 9, 0))

        next_run = advance_schedule(current, ScheduledReport.Frequency.MONTHLY)

        self.assertEqual(next_run.date().isoformat(), "2027-02-28")
