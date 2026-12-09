import json

from django.core.serializers.json import DjangoJSONEncoder
from django.db.models import Count
from django.utils import timezone

from apps.audit.models import AuditLog
from apps.approvals.models import DocumentRequest
from apps.documents.models import DocumentAttachment
from apps.organizations.models import DataSubjectExport


def build_dsar_export(export):
    user = export.subject_user
    profile = getattr(user, "profile", None) if user else None
    requests = DocumentRequest.objects.filter(
        organization=export.organization,
        **({"created_by": user} if user else {}),
    ).values(
        "id", "title", "category", "priority", "status", "created_at", "submitted_at", "approved_at", "rejected_at",
    )
    request_ids = list(requests.values_list("id", flat=True))
    attachments = DocumentAttachment.objects.filter(request_id__in=request_ids).values(
        "id", "request_id", "original_filename", "file_type", "file_size", "file_sha256",
        "processing_status", "virus_scan_status", "ai_category", "risk_level", "created_at",
    )
    audit_logs = AuditLog.objects.filter(
        organization=export.organization,
        user=user,
    ).values("action", "model_name", "object_id", "message", "created_at") if user else AuditLog.objects.none()
    data = {
        "subject": {
            "user_id": user.pk if user else None,
            "email": user.email if user else export.subject_email,
            "full_name": user.full_name if user else "",
            "username": user.username if user else "",
            "department": profile.department.name if profile and profile.department_id else None,
            "role": profile.role if profile else None,
        },
        "requests": list(requests),
        "attachments": list(attachments),
        "audit_events": list(audit_logs),
    }
    return json.loads(json.dumps(data, cls=DjangoJSONEncoder))


def execute_dsar_export(export):
    try:
        export.export_data = build_dsar_export(export)
        export.status = DataSubjectExport.Status.COMPLETED
        export.error_message = ""
        export.completed_at = timezone.now()
    except Exception as error:
        export.status = DataSubjectExport.Status.FAILED
        export.error_message = str(error)
        export.completed_at = timezone.now()
    export.save(update_fields=["export_data", "status", "error_message", "completed_at"])
    return export


def build_compliance_summary(organization):
    attachments = DocumentAttachment.objects.filter(request__organization=organization)
    requests = DocumentRequest.objects.filter(organization=organization)
    return {
        "active_legal_holds": organization.legal_holds.filter(is_active=True).count(),
        "held_requests": organization.legal_holds.filter(is_active=True, document_request__isnull=False).values("document_request_id").distinct().count(),
        "dsar_exports": {
            "pending": organization.data_subject_exports.filter(status=DataSubjectExport.Status.PENDING).count(),
            "completed": organization.data_subject_exports.filter(status=DataSubjectExport.Status.COMPLETED).count(),
            "failed": organization.data_subject_exports.filter(status=DataSubjectExport.Status.FAILED).count(),
        },
        "privacy_findings": attachments.filter(privacy_scan__finding_count__gt=0).count(),
        "pending_virus_scans": attachments.filter(virus_scan_status__in=["PENDING", "SCANNING"]).count(),
        "requests_by_status": list(requests.values("status").annotate(total=Count("id")).order_by("status")),
    }
