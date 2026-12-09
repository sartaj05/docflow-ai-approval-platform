from django.utils import timezone
from django.utils.dateparse import parse_date
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.identity_views import is_org_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.organizations.models import ComplianceAttestationSchedule, ComplianceEvidencePack
from apps.organizations.services.evidence_packs import build_evidence_pack


def _pack_data(pack):
    return {
        "id": pack.pk,
        "name": pack.name,
        "period_start": pack.period_start,
        "period_end": pack.period_end,
        "status": pack.status,
        "evidence": pack.evidence,
        "checksum": pack.checksum,
        "generated_at": pack.generated_at,
        "error_message": pack.error_message,
    }


def _schedule_data(schedule):
    return {
        "id": schedule.pk,
        "name": schedule.name,
        "cadence": schedule.cadence,
        "recipient_emails": schedule.recipient_emails,
        "next_run_at": schedule.next_run_at,
        "last_run_at": schedule.last_run_at,
        "last_status": schedule.last_status,
        "is_active": schedule.is_active,
    }


class EvidencePackView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Compliance reporting is not allowed."}, status=403)
        packs = ComplianceEvidencePack.objects.filter(organization=organization)[:100]
        return Response([_pack_data(pack) for pack in packs])

    def post(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can generate evidence packs."}, status=403)
        end = parse_date(str(request.data.get("period_end", ""))) if request.data.get("period_end") else timezone.localdate()
        start = parse_date(str(request.data.get("period_start", ""))) if request.data.get("period_start") else end.replace(day=1)
        if not start or not end or start > end:
            return Response({"detail": "A valid period_start and period_end are required."}, status=400)
        pack = build_evidence_pack(
            organization=organization,
            period_start=start,
            period_end=end,
            generated_by=request.user,
            name=str(request.data.get("name", "")).strip(),
        )
        return Response(_pack_data(pack), status=201)


class AttestationScheduleView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Compliance reporting is not allowed."}, status=403)
        schedules = ComplianceAttestationSchedule.objects.filter(organization=organization)
        return Response([_schedule_data(schedule) for schedule in schedules])

    def post(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage attestations."}, status=403)
        name = str(request.data.get("name", "")).strip()
        cadence = str(request.data.get("cadence", ComplianceAttestationSchedule.Cadence.MONTHLY)).upper()
        if not name or cadence not in ComplianceAttestationSchedule.Cadence.values:
            return Response({"detail": "name and a valid cadence are required."}, status=400)
        schedule = ComplianceAttestationSchedule.objects.create(
            organization=organization,
            name=name,
            cadence=cadence,
            recipient_emails=request.data.get("recipient_emails", []),
            next_run_at=request.data.get("next_run_at") or timezone.now(),
            created_by=request.user,
        )
        return Response(_schedule_data(schedule), status=201)
