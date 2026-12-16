from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.reports.models import ReportDownloadLog, ScheduledReport, ScheduledReportExecution
from apps.reports.services.report_helpers import can_view_reports


def _execution_payload(item):
    return {
        "id": item.pk,
        "schedule_id": item.schedule_id,
        "status": item.status,
        "filename": item.filename,
        "file_size": item.file_size,
        "file_sha256": item.file_sha256,
        "recipient_count": item.recipient_count,
        "error_message": item.error_message,
        "started_at": item.started_at,
        "completed_at": item.completed_at,
    }


def _download_payload(item):
    return {
        "id": item.pk,
        "scheduled_report_id": item.scheduled_report_id,
        "report_type": item.report_type,
        "filename": item.filename,
        "file_size": item.file_size,
        "file_sha256": item.file_sha256,
        "user_id": item.user_id,
        "downloaded_at": item.downloaded_at,
    }


class ScheduledReportExecutionHistoryView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request, schedule_pk):
        organization = get_user_organization(request.user)
        if not can_view_reports(request.user) or not organization:
            return Response({"detail": "You do not have access to report history."}, status=403)
        schedule = ScheduledReport.objects.filter(
            pk=schedule_pk,
            organization=organization,
        ).first()
        if not schedule:
            return Response({"detail": "Scheduled report not found."}, status=404)
        executions = ScheduledReportExecution.objects.filter(
            schedule=schedule,
            organization=organization,
        )[:100]
        return Response([_execution_payload(item) for item in executions])


class ReportDownloadHistoryView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        if not can_view_reports(request.user) or not organization:
            return Response({"detail": "You do not have access to report history."}, status=403)
        downloads = ReportDownloadLog.objects.filter(
            organization=organization,
        )[:100]
        return Response([_download_payload(item) for item in downloads])
