from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import UserRole
from apps.api.audit_feed_view import audit_queryset
from apps.api.permissions import HasActiveWorkspace
from apps.audit.models import verify_audit_chain


class AuditChainVerificationView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        profile = getattr(request.user, "profile", None)
        if not request.user.is_superuser and (
            not profile or profile.role not in {UserRole.ORG_ADMIN, UserRole.AUDITOR}
        ):
            return Response({"detail": "You do not have access to audit logs."}, status=403)
        logs = audit_queryset(request.user).order_by("organization_id", "created_at", "pk")
        broken = verify_audit_chain(logs)
        return Response(
            {
                "valid": broken is None,
                "algorithm": "sha256",
                "checked": logs.count(),
                "broken_audit_log_id": broken.pk if broken else None,
            },
            status=409 if broken else 200,
        )
