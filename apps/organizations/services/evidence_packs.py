import hashlib
import json
from datetime import timedelta

from django.core.serializers.json import DjangoJSONEncoder
from django.db.models import Count
from django.utils import timezone

from apps.approvals.models import DocumentRequest
from apps.audit.models import AuditLog, verify_audit_chain
from apps.documents.models import DocumentAttachment
from apps.organizations.models import ComplianceAttestationSchedule, ComplianceEvidencePack
from apps.organizations.services.compliance import build_compliance_summary


def _next_run(now, cadence):
    days = {
        ComplianceAttestationSchedule.Cadence.WEEKLY: 7,
        ComplianceAttestationSchedule.Cadence.MONTHLY: 30,
        ComplianceAttestationSchedule.Cadence.QUARTERLY: 90,
    }[cadence]
    return now + timedelta(days=days)


def build_evidence_pack(*, organization, period_start=None, period_end=None, generated_by=None, name=""):
    period_end = period_end or timezone.localdate()
    period_start = period_start or period_end.replace(day=1)
    request_qs = DocumentRequest.objects.filter(
        organization=organization,
        created_at__date__gte=period_start,
        created_at__date__lte=period_end,
    )
    attachment_qs = DocumentAttachment.objects.filter(
        request__organization=organization,
        created_at__date__gte=period_start,
        created_at__date__lte=period_end,
    )
    audit_qs = AuditLog.objects.filter(
        organization=organization,
        created_at__date__gte=period_start,
        created_at__date__lte=period_end,
    )
    audit_chain_qs = AuditLog.objects.filter(organization=organization)
    evidence = {
        "period": {"start": period_start, "end": period_end},
        "compliance_summary": build_compliance_summary(organization),
        "requests": {
            "total": request_qs.count(),
            "by_status": list(request_qs.values("status").annotate(total=Count("id")).order_by("status")),
        },
        "documents": {
            "total": attachment_qs.count(),
            "virus_clean": attachment_qs.filter(virus_scan_status="CLEAN").count(),
            "quarantined": attachment_qs.filter(virus_scan_status="INFECTED").count(),
        },
        "audit": {
            "event_count": audit_qs.count(),
            "chain_valid": verify_audit_chain(audit_chain_qs) is None,
        },
    }
    canonical = json.dumps(
        evidence,
        cls=DjangoJSONEncoder,
        sort_keys=True,
        separators=(",", ":"),
    ).encode("utf-8")
    return ComplianceEvidencePack.objects.create(
        organization=organization,
        name=name or f"Compliance evidence {period_start} to {period_end}",
        period_start=period_start,
        period_end=period_end,
        status=ComplianceEvidencePack.Status.GENERATED,
        evidence=json.loads(canonical),
        checksum=hashlib.sha256(canonical).hexdigest(),
        generated_by=generated_by,
        generated_at=timezone.now(),
    )


def run_due_attestations(now=None):
    now = now or timezone.now()
    summary = {"checked": 0, "generated": 0, "failed": 0}
    schedules = ComplianceAttestationSchedule.objects.select_related("organization").filter(
        is_active=True,
        next_run_at__lte=now,
    )
    for schedule in schedules:
        summary["checked"] += 1
        period_end = timezone.localdate()
        period_start = period_end - timedelta(days=6)
        if schedule.cadence == ComplianceAttestationSchedule.Cadence.MONTHLY:
            period_start = period_end.replace(day=1)
        elif schedule.cadence == ComplianceAttestationSchedule.Cadence.QUARTERLY:
            period_start = period_end - timedelta(days=89)
        try:
            build_evidence_pack(
                organization=schedule.organization,
                period_start=period_start,
                period_end=period_end,
                generated_by=schedule.created_by,
                name=schedule.name,
            )
            schedule.last_status = ComplianceEvidencePack.Status.GENERATED
            schedule.last_error = ""
            summary["generated"] += 1
        except Exception as exc:
            schedule.last_status = ComplianceEvidencePack.Status.FAILED
            schedule.last_error = str(exc)
            summary["failed"] += 1
        schedule.last_run_at = now
        schedule.next_run_at = _next_run(now, schedule.cadence)
        schedule.save(update_fields=["last_status", "last_error", "last_run_at", "next_run_at", "updated_at"])
    return summary
