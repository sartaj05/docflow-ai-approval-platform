from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.services.access_control import is_delegated_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.documents.models import DocumentDLPScan, DocumentSecurityPolicy
from apps.documents.services.document_security import scan_attachment_for_dlp
from apps.api.document_common import get_visible_attachment


def _policy_data(policy):
    return {
        "id": policy.pk,
        "organization_id": policy.organization_id,
        "watermark_enabled": policy.watermark_enabled,
        "watermark_text": policy.watermark_text,
        "require_dlp_scan": policy.require_dlp_scan,
        "block_download_on_dlp": policy.block_download_on_dlp,
        "allowed_download_roles": policy.allowed_download_roles,
        "updated_at": policy.updated_at,
    }


class DocumentSecurityPolicyView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        policy, _ = DocumentSecurityPolicy.objects.get_or_create(organization=organization)
        return Response(_policy_data(policy))

    def post(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_delegated_admin(request.user, organization, "documents.manage"):
            return Response({"detail": "Document security administration is not allowed."}, status=403)
        policy, _ = DocumentSecurityPolicy.objects.get_or_create(organization=organization)
        allowed_roles = request.data.get("allowed_download_roles", policy.allowed_download_roles)
        if not isinstance(allowed_roles, list):
            return Response({"detail": "allowed_download_roles must be a list."}, status=400)
        for field in (
            "watermark_enabled",
            "require_dlp_scan",
            "block_download_on_dlp",
            "watermark_text",
        ):
            if field in request.data:
                setattr(policy, field, request.data[field])
        policy.allowed_download_roles = allowed_roles
        policy.save()
        return Response(_policy_data(policy))


class DocumentDLPScanView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request, attachment_pk):
        attachment = get_visible_attachment(request.user, attachment_pk)
        if not attachment:
            return Response({"detail": "Not found."}, status=404)
        scan = getattr(attachment, "dlp_scan", None)
        if not scan:
            return Response({"attachment_id": attachment.pk, "status": "PENDING", "finding_count": 0})
        return Response({
            "attachment_id": attachment.pk,
            "status": scan.status,
            "finding_count": scan.finding_count,
            "findings": scan.findings,
            "scanned_at": scan.scanned_at,
        })

    def post(self, request, attachment_pk):
        attachment = get_visible_attachment(request.user, attachment_pk)
        if not attachment:
            return Response({"detail": "Not found."}, status=404)
        scan = scan_attachment_for_dlp(attachment, scanned_by=request.user)
        return Response({
            "attachment_id": attachment.pk,
            "status": scan.status,
            "finding_count": scan.finding_count,
            "findings": scan.findings,
            "scanned_at": scan.scanned_at,
        })
