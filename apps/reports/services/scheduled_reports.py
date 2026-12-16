import calendar
import csv
import hashlib
from datetime import timedelta

from django.core.mail import EmailMultiAlternatives
from django.http import HttpResponse
from django.test import RequestFactory
from django.utils import timezone

from apps.approvals.models import DocumentRequest
from apps.dashboard.services.analytics import (
    build_sla_analytics,
    build_turnaround_analytics,
)
from apps.notifications.emails.email_service import (
    get_email_connection_for_organization,
    get_from_email_for_organization,
    is_email_enabled,
)
from apps.reports.models import ScheduledReport, ScheduledReportExecution
from apps.reports.services.report_helpers import (
    apply_report_filters,
    export_requests_to_csv,
    get_report_queryset,
)


def advance_schedule(current, frequency):
    if frequency == ScheduledReport.Frequency.DAILY:
        return current + timedelta(days=1)
    if frequency == ScheduledReport.Frequency.WEEKLY:
        return current + timedelta(days=7)
    month = current.month + 1
    year = current.year
    if month > 12:
        month = 1
        year += 1
    day = min(current.day, calendar.monthrange(year, month)[1])
    return current.replace(year=year, month=month, day=day)


def _analytics_csv(queryset):
    response = HttpResponse(content_type="text/csv")
    writer = csv.writer(response)
    turnaround = build_turnaround_analytics(queryset)
    sla = build_sla_analytics(queryset)
    writer.writerow(["Metric", "Value"])
    writer.writerow(["Completed requests", turnaround["completed_count"]])
    writer.writerow(["Average turnaround hours", turnaround["average_hours"]])
    writer.writerow(["Median turnaround hours", turnaround["median_hours"]])
    writer.writerow(["SLA steps", sla["total_steps"]])
    writer.writerow(["SLA breaches", sla["breached_steps"]])
    writer.writerow(["SLA breach rate", sla["breach_rate"]])
    return response.content


def build_scheduled_report_csv(schedule):
    if schedule.created_by_id:
        base_queryset = get_report_queryset(schedule.created_by)
    else:
        base_queryset = DocumentRequest.objects.filter(
            organization=schedule.organization
        )
    request = RequestFactory().get("/", data=schedule.filters or {})
    queryset = apply_report_filters(base_queryset, request)
    if schedule.report_type == ScheduledReport.ReportType.ANALYTICS:
        return "approval_analytics.csv", _analytics_csv(queryset)
    response = export_requests_to_csv(queryset)
    return "approval_requests_report.csv", response.content


def send_scheduled_report(schedule):
    if not is_email_enabled():
        raise RuntimeError("Email notifications are disabled.")
    recipients = [email for email in schedule.recipient_emails if email]
    if not recipients:
        raise ValueError("A scheduled report must have at least one recipient email.")

    filename, content = build_scheduled_report_csv(schedule)
    email = EmailMultiAlternatives(
        subject=f"DocFlow report: {schedule.name}",
        body=(
            f"Attached is the scheduled {schedule.get_report_type_display().lower()} "
            f"for {schedule.organization.name}."
        ),
        from_email=get_from_email_for_organization(schedule.organization),
        to=recipients,
        connection=get_email_connection_for_organization(schedule.organization),
    )
    email.attach(filename, content, "text/csv")
    email.send(fail_silently=False)
    return {
        "filename": filename,
        "content": content,
        "recipient_count": len(recipients),
    }


def run_due_scheduled_reports(now=None):
    now = now or timezone.now()
    summary = {"checked": 0, "sent": 0, "failed": 0}
    schedules = ScheduledReport.objects.select_related(
        "organization", "created_by"
    ).filter(is_active=True, next_run_at__lte=now)
    for schedule in schedules:
        summary["checked"] += 1
        schedule.last_run_at = now
        execution = ScheduledReportExecution.objects.create(
            schedule=schedule,
            organization=schedule.organization,
            status=ScheduledReportExecution.Status.RUNNING,
            started_at=now,
        )
        try:
            result = send_scheduled_report(schedule)
            content = result["content"]
            schedule.last_status = "SENT"
            schedule.last_error = ""
            execution.status = ScheduledReportExecution.Status.SENT
            execution.filename = result["filename"]
            execution.file_size = len(content)
            execution.file_sha256 = hashlib.sha256(content).hexdigest()
            execution.recipient_count = result["recipient_count"]
            execution.completed_at = timezone.now()
            summary["sent"] += 1
        except Exception as exc:
            schedule.last_status = "FAILED"
            schedule.last_error = str(exc)
            execution.status = ScheduledReportExecution.Status.FAILED
            execution.error_message = str(exc)
            execution.completed_at = timezone.now()
            summary["failed"] += 1
        execution.save(
            update_fields=[
                "status",
                "filename",
                "file_size",
                "file_sha256",
                "recipient_count",
                "error_message",
                "completed_at",
            ]
        )
        schedule.next_run_at = advance_schedule(schedule.next_run_at, schedule.frequency)
        while schedule.next_run_at <= now:
            schedule.next_run_at = advance_schedule(schedule.next_run_at, schedule.frequency)
        schedule.save(
            update_fields=[
                "last_run_at",
                "last_status",
                "last_error",
                "next_run_at",
                "updated_at",
            ]
        )
    return summary
