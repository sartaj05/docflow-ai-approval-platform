import hashlib

from apps.api.permissions import get_user_organization
from apps.reports.models import ReportDownloadLog, ScheduledReport


def record_report_download(request, response, *, report_type, filename):
    """Persist download metadata without storing a second copy of the report."""

    organization = get_user_organization(request.user)
    if not organization:
        return None

    schedule = None
    schedule_id = request.query_params.get("scheduled_report_id")
    if schedule_id:
        schedule = ScheduledReport.objects.filter(
            pk=schedule_id,
            organization=organization,
        ).first()

    content = response.content
    return ReportDownloadLog.objects.create(
        organization=organization,
        user=request.user,
        scheduled_report=schedule,
        report_type=report_type,
        filename=filename,
        filters={key: value for key, value in request.query_params.items()},
        file_size=len(content),
        file_sha256=hashlib.sha256(content).hexdigest(),
    )
