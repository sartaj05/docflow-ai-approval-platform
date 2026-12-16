import csv

from django.http import HttpResponse
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import UserRole
from apps.api.audit_feed_view import audit_queryset
from apps.api.permissions import HasActiveWorkspace
from apps.api.permissions import get_user_organization
from apps.audit.models import AuditAction, verify_audit_chain
from apps.audit.services.audit_logger import create_audit_log


class AuditExportView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not request.user.is_superuser and getattr(
            getattr(request.user, "profile", None), "role", None
        ) not in {UserRole.ORG_ADMIN, UserRole.AUDITOR}:
            return Response({"detail": "You do not have access to audit logs."}, status=403)

        logs = audit_queryset(request.user).order_by("organization_id", "created_at", "pk")
        broken = verify_audit_chain(logs)
        if broken:
            return Response(
                {
                    "detail": "Audit chain verification failed.",
                    "audit_log_id": broken.pk,
                },
                status=409,
            )

        response = HttpResponse(content_type="text/csv")
        response["Content-Disposition"] = 'attachment; filename="audit-logs.csv"'
        writer = csv.writer(response)
        writer.writerow(
            [
                "id",
                "organization_id",
                "user_id",
                "action",
                "model_name",
                "object_id",
                "message",
                "created_at",
                "previous_hash",
                "event_hash",
            ]
        )
        for item in logs:
            writer.writerow(
                [
                    item.pk,
                    item.organization_id,
                    item.user_id,
                    item.action,
                    item.model_name,
                    item.object_id,
                    item.message,
                    item.created_at.isoformat(),
                    item.previous_hash,
                    item.event_hash,
                ]
            )
        create_audit_log(
            request=request,
            organization=get_user_organization(request.user),
            action=AuditAction.EXPORTED,
            model_name="AuditLog",
            message="Audit logs exported as CSV.",
            extra_data={"record_count": logs.count()},
        )
        return response
