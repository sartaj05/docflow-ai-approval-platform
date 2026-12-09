import hashlib

from django.db import transaction
from django.utils import timezone
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import User, UserRole
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.approvals.models import DocumentRequest, RequestStatus
from apps.audit.models import AuditAction
from apps.audit.services.audit_logger import create_audit_log
from apps.reports.models import ElectronicSignatureRequest, ElectronicSignatureStatus
from apps.reports.services.signature_service import (
    create_or_get_certificate_signature,
    get_client_ip,
    get_final_approver,
)


def _serialize_signature(item):
    if not item:
        return {"status": "NOT_REQUESTED"}
    return {
        "id": item.pk,
        "request_id": item.document_request_id,
        "signer_id": item.signer_id,
        "signer": item.signer.display_name,
        "status": item.status,
        "consent_text": item.consent_text,
        "decline_reason": item.decline_reason,
        "signature_hash": item.signature_hash,
        "requested_at": item.requested_at,
        "signed_at": item.signed_at,
        "expires_at": item.expires_at,
    }


class SignatureWorkflowView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def _request(self, request, pk):
        document_request = DocumentRequest.objects.filter(
            pk=pk,
            organization=get_user_organization(request.user),
        ).first()
        if not document_request:
            return None, Response({"detail": "Not found."}, status=404)
        return document_request, None

    def get(self, request, pk):
        document_request, error = self._request(request, pk)
        if error:
            return error
        signature = ElectronicSignatureRequest.objects.select_related("signer").filter(
            document_request=document_request
        ).first()
        return Response(_serialize_signature(signature))

    @transaction.atomic
    def post(self, request, pk):
        document_request, error = self._request(request, pk)
        if error:
            return error
        if document_request.status != RequestStatus.APPROVED:
            return Response({"detail": "Electronic signatures are available after approval."}, status=409)
        profile = getattr(request.user, "profile", None)
        if request.user.pk != document_request.created_by_id and (
            not profile or profile.role != UserRole.ORG_ADMIN
        ):
            return Response({"detail": "Only the request owner or an organization admin can request a signature."}, status=403)
        if ElectronicSignatureRequest.objects.filter(document_request=document_request).exists():
            return Response({"detail": "A signature request already exists."}, status=409)

        signer_id = request.data.get("signer_id")
        signer = User.objects.filter(
            pk=signer_id,
            is_active=True,
            profile__organization=get_user_organization(request.user),
            profile__is_active=True,
        ).select_related("profile").first() if signer_id else get_final_approver(document_request)
        if not signer:
            return Response({"detail": "A valid signer is required."}, status=400)
        item = ElectronicSignatureRequest.objects.create(
            document_request=document_request,
            signer=signer,
            requested_by=request.user,
            expires_at=request.data.get("expires_at") or None,
        )
        create_audit_log(
            request=request,
            organization=document_request.organization,
            action=AuditAction.UPDATED,
            model_name="ElectronicSignatureRequest",
            object_id=item.pk,
            message=f"Electronic signature requested from {signer.display_name}.",
        )
        return Response(_serialize_signature(item), status=201)


class SignatureActionView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    @transaction.atomic
    def post(self, request, pk, action):
        # A signer may be an external approver who is not assigned to an
        # approval step. Scope by the signer's active organization instead of
        # the approval-step visibility rules used by the request list API.
        organization = get_user_organization(request.user)
        document_request = DocumentRequest.objects.filter(
            pk=pk,
            organization=organization,
        ).first()
        if not document_request:
            return Response({"detail": "Not found."}, status=404)
        item = ElectronicSignatureRequest.objects.select_for_update().select_related(
            "signer", "document_request"
        ).filter(document_request=document_request).first()
        if not item:
            return Response({"detail": "No electronic signature request exists."}, status=404)
        if item.signer_id != request.user.pk:
            return Response({"detail": "Only the assigned signer can complete this request."}, status=403)
        if item.status != ElectronicSignatureStatus.PENDING:
            return Response({"detail": "This signature request is no longer pending."}, status=409)
        if item.expires_at and item.expires_at <= timezone.now():
            item.status = ElectronicSignatureStatus.EXPIRED
            item.save(update_fields=["status", "updated_at"])
            return Response({"detail": "This signature request has expired."}, status=409)

        if action == "sign":
            if request.data.get("consent") is not True:
                return Response({"detail": "Explicit consent is required to sign."}, status=400)
            consent_text = str(request.data.get("consent_text") or "I agree to sign this approval electronically.").strip()
            signed_at = timezone.now()
            item.status = ElectronicSignatureStatus.SIGNED
            item.consent_text = consent_text
            item.signed_at = signed_at
            item.ip_address = get_client_ip(request)
            item.user_agent = request.META.get("HTTP_USER_AGENT", "")
            item.signature_hash = hashlib.sha256(
                f"{document_request.pk}|{item.signer_id}|{consent_text}|{signed_at.isoformat()}".encode()
            ).hexdigest()
            item.save(
                update_fields=[
                    "status",
                    "consent_text",
                    "signed_at",
                    "ip_address",
                    "user_agent",
                    "signature_hash",
                    "updated_at",
                ]
            )
            create_or_get_certificate_signature(
                document_request,
                request=request,
                signer=request.user,
            )
            message = "Electronic signature completed."
        elif action == "decline":
            reason = str(request.data.get("reason") or "").strip()
            if not reason:
                return Response({"detail": "A reason is required to decline."}, status=400)
            item.status = ElectronicSignatureStatus.DECLINED
            item.decline_reason = reason
            item.save(update_fields=["status", "decline_reason", "updated_at"])
            message = "Electronic signature declined."
        else:
            return Response({"detail": "Unsupported signature action."}, status=400)

        create_audit_log(
            request=request,
            organization=document_request.organization,
            action=AuditAction.UPDATED,
            model_name="ElectronicSignatureRequest",
            object_id=item.pk,
            message=message,
            extra_data={"status": item.status},
        )
        return Response(_serialize_signature(item))
