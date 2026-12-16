from django.utils import timezone
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.identity_views import is_org_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.accounts.models import User
from apps.organizations.models import DataSubjectExport, LegalHold
from apps.documents.models import DocumentRetentionPolicy
from apps.organizations.services.compliance import build_compliance_summary, execute_dsar_export
from apps.approvals.models import DocumentRequest


def _hold_data(hold):
    return {"id": hold.pk, "name": hold.name, "reason": hold.reason, "scope": hold.scope, "document_request_id": hold.document_request_id, "is_active": hold.is_active, "created_at": hold.created_at, "released_at": hold.released_at}


class LegalHoldView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def _organization(self, request):
        return get_user_organization(request.user) if is_org_admin(request.user) else False

    def get(self, request):
        organization = get_user_organization(request.user)
        if not organization:
            return Response({"detail": "An active organization is required."}, status=400)
        return Response([_hold_data(hold) for hold in organization.legal_holds.all()])

    def post(self, request):
        organization = self._organization(request)
        if organization is False:
            return Response({"detail": "Only organization admins can manage legal holds."}, status=403)
        scope = str(request.data.get("scope", LegalHold.Scope.REQUEST)).upper()
        if scope not in LegalHold.Scope.values:
            return Response({"detail": "Unsupported legal hold scope."}, status=400)
        request_obj = None
        if scope == LegalHold.Scope.REQUEST:
            request_obj = DocumentRequest.objects.filter(pk=request.data.get("document_request_id"), organization=organization).first()
            if not request_obj:
                return Response({"detail": "A request-scoped hold requires an organization request."}, status=400)
        if not request.data.get("name") or not request.data.get("reason"):
            return Response({"detail": "name and reason are required."}, status=400)
        hold = LegalHold.objects.create(
            organization=organization, name=str(request.data["name"]).strip(),
            reason=str(request.data["reason"]).strip(), scope=scope,
            document_request=request_obj, created_by=request.user,
        )
        return Response(_hold_data(hold), status=201)


class LegalHoldReleaseView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, pk):
        organization = get_user_organization(request.user)
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can release legal holds."}, status=403)
        hold = LegalHold.objects.filter(pk=pk, organization=organization, is_active=True).first()
        if not hold:
            return Response({"detail": "Active legal hold not found."}, status=404)
        hold.is_active = False
        hold.released_at = timezone.now()
        hold.released_by = request.user
        hold.save(update_fields=["is_active", "released_at", "released_by"])
        return Response(_hold_data(hold))


def _export_data(export):
    return {"id": export.pk, "subject_user_id": export.subject_user_id, "subject_email": export.subject_email, "status": export.status, "export_data": export.export_data, "error_message": export.error_message, "completed_at": export.completed_at, "created_at": export.created_at}


class DataSubjectExportView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can access DSAR exports."}, status=403)
        return Response([_export_data(item) for item in organization.data_subject_exports.all()])

    def post(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can create DSAR exports."}, status=403)
        user = None
        if request.data.get("user_id"):
            user = User.objects.filter(pk=request.data["user_id"], profile__organization=organization).first()
            if not user:
                return Response({"detail": "User is outside the organization."}, status=400)
        email = str(request.data.get("email", user.email if user else "")).strip().lower()
        if not user and not email:
            return Response({"detail": "user_id or email is required."}, status=400)
        export = DataSubjectExport.objects.create(organization=organization, requested_by=request.user, subject_user=user, subject_email=email)
        return Response(_export_data(execute_dsar_export(export)), status=201)


class DataSubjectExportDetailView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request, pk):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can access DSAR exports."}, status=403)
        export = DataSubjectExport.objects.filter(pk=pk, organization=organization).first()
        return Response(_export_data(export)) if export else Response({"detail": "Export not found."}, status=404)


class ComplianceSummaryView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        profile = getattr(request.user, "profile", None)
        if not organization or not profile or profile.role not in {"ORG_ADMIN", "AUDITOR"}:
            return Response({"detail": "Compliance reporting is not allowed."}, status=403)
        return Response(build_compliance_summary(organization))


class RetentionPolicyView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        profile = getattr(request.user, "profile", None)
        if not organization or not profile or profile.role not in {"ORG_ADMIN", "AUDITOR"}:
            return Response({"detail": "Compliance reporting is not allowed."}, status=403)
        policy, _ = DocumentRetentionPolicy.objects.get_or_create(organization=organization)
        return Response({
            "retention_days": policy.retention_days,
            "quarantine_retention_days": policy.quarantine_retention_days,
            "is_active": policy.is_active,
            "updated_at": policy.updated_at,
        })

    def patch(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can update retention controls."}, status=403)
        policy, _ = DocumentRetentionPolicy.objects.get_or_create(organization=organization)
        for field in ("retention_days", "quarantine_retention_days"):
            if field in request.data:
                try:
                    value = int(request.data[field])
                except (TypeError, ValueError):
                    return Response({"detail": f"{field} must be a positive integer."}, status=400)
                if value < 1:
                    return Response({"detail": f"{field} must be a positive integer."}, status=400)
                setattr(policy, field, value)
        if "is_active" in request.data:
            policy.is_active = bool(request.data["is_active"])
        policy.save()
        return Response({
            "retention_days": policy.retention_days,
            "quarantine_retention_days": policy.quarantine_retention_days,
            "is_active": policy.is_active,
            "updated_at": policy.updated_at,
        })
