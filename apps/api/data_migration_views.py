from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.identity_views import is_org_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.organizations.models import DataMigrationJob, DataMigrationKind, DataMigrationStatus
from apps.organizations.services.data_migration import run_export, run_import


def _job_data(job, include_artifact=False):
    data = {
        "id": job.pk,
        "kind": job.kind,
        "status": job.status,
        "dry_run": job.dry_run,
        "record_counts": job.record_counts,
        "checksum": job.checksum,
        "error_message": job.error_message,
        "started_at": job.started_at,
        "completed_at": job.completed_at,
        "created_at": job.created_at,
    }
    if include_artifact:
        data["artifact"] = job.artifact
    return data


class DataMigrationView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage data migrations."}, status=403)
        return Response([_job_data(job) for job in DataMigrationJob.objects.filter(organization=organization)])

    def post(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage data migrations."}, status=403)
        kind = str(request.data.get("kind", "")).upper()
        if kind not in {DataMigrationKind.IMPORT, DataMigrationKind.EXPORT}:
            return Response({"detail": "kind must be IMPORT or EXPORT."}, status=400)
        payload = request.data.get("payload", {})
        if not isinstance(payload, dict):
            return Response({"detail": "payload must be an object."}, status=400)
        job = DataMigrationJob.objects.create(
            organization=organization,
            requested_by=request.user,
            kind=kind,
            dry_run=bool(request.data.get("dry_run", False)),
            payload=payload,
        )
        try:
            job = run_export(job) if kind == DataMigrationKind.EXPORT else run_import(job)
        except Exception as error:
            return Response({"detail": str(error), "job": _job_data(job)}, status=400)
        return Response(_job_data(job, include_artifact=True), status=201)


class DataMigrationDetailView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request, pk):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can access data migrations."}, status=403)
        job = DataMigrationJob.objects.filter(pk=pk, organization=organization).first()
        return Response(_job_data(job, include_artifact=True)) if job else Response({"detail": "Migration not found."}, status=404)


class DataMigrationRestoreView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, pk):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can restore data."}, status=403)
        source = DataMigrationJob.objects.filter(
            pk=pk,
            organization=organization,
            kind=DataMigrationKind.EXPORT,
            status=DataMigrationStatus.COMPLETED,
        ).first()
        if not source:
            return Response({"detail": "Completed export not found."}, status=404)
        job = DataMigrationJob.objects.create(
            organization=organization,
            requested_by=request.user,
            kind=DataMigrationKind.RESTORE,
            payload=source.artifact,
        )
        try:
            job = run_import(job)
        except Exception as error:
            return Response({"detail": str(error), "job": _job_data(job)}, status=400)
        return Response(_job_data(job, include_artifact=True), status=201)
