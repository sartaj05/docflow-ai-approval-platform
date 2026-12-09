from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.approvals.models import DocumentRequest
from apps.reports.models import ElectronicSignatureRequest, ExternalSignatureEnvelope, SignatureProviderConfig
from apps.reports.services.external_signature import ExternalSignatureError, send_signature_envelope, sync_signature_envelope


def _is_admin(user):
    return user.is_superuser or getattr(getattr(user, "profile", None), "role", "") == "ORG_ADMIN"


class SignatureProviderConfigView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not _is_admin(request.user):
            return Response({"detail": "Only organization admins can manage signature providers."}, status=403)
        configs = SignatureProviderConfig.objects.filter(organization=get_user_organization(request.user))
        return Response([
            {
                "id": item.pk,
                "provider": item.provider,
                "name": item.name,
                "api_base_url": item.api_base_url,
                "account_id": item.account_id,
                "is_active": item.is_active,
                "access_token_configured": bool(item.access_token),
            }
            for item in configs
        ])

    def post(self, request):
        if not _is_admin(request.user):
            return Response({"detail": "Only organization admins can manage signature providers."}, status=403)
        required = ["provider", "name", "api_base_url", "access_token"]
        missing = [field for field in required if not request.data.get(field)]
        if missing:
            return Response({"detail": f"Missing fields: {', '.join(missing)}."}, status=400)
        config = SignatureProviderConfig.objects.create(
            organization=get_user_organization(request.user),
            provider=request.data["provider"],
            name=request.data["name"],
            api_base_url=str(request.data["api_base_url"]).rstrip("/"),
            account_id=request.data.get("account_id", ""),
            access_token=request.data["access_token"],
            created_by=request.user,
        )
        return Response({"id": config.pk, "provider": config.provider, "name": config.name}, status=201)


class SignatureProviderEnvelopeView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, pk):
        organization = get_user_organization(request.user)
        document_request = DocumentRequest.objects.filter(pk=pk, organization=organization).first()
        if not document_request:
            return Response({"detail": "Not found."}, status=404)
        signature_request = ElectronicSignatureRequest.objects.select_related("signer").filter(
            document_request=document_request
        ).first()
        if not signature_request:
            return Response({"detail": "Create an electronic signature request first."}, status=404)
        config = SignatureProviderConfig.objects.filter(
            pk=request.data.get("provider_config_id"),
            organization=organization,
            is_active=True,
        ).first()
        if not config:
            return Response({"detail": "Active signature provider not found."}, status=404)
        try:
            envelope = send_signature_envelope(
                signature_request=signature_request,
                provider_config=config,
            )
        except ExternalSignatureError as exc:
            return Response({"detail": str(exc)}, status=502)
        return Response({
            "id": envelope.pk,
            "provider": config.provider,
            "external_id": envelope.external_id,
            "status": envelope.status,
            "signing_url": envelope.signing_url,
        }, status=201)

    def get(self, request, pk):
        envelope = ExternalSignatureEnvelope.objects.select_related(
            "provider_config", "signature_request__document_request"
        ).filter(
            signature_request__document_request_id=pk,
            signature_request__document_request__organization=get_user_organization(request.user),
        ).first()
        if not envelope:
            return Response({"detail": "Provider envelope not found."}, status=404)
        try:
            envelope = sync_signature_envelope(envelope)
        except Exception as exc:
            return Response({"detail": str(exc)}, status=502)
        return Response({
            "id": envelope.pk,
            "provider": envelope.provider_config.provider,
            "external_id": envelope.external_id,
            "status": envelope.status,
            "signing_url": envelope.signing_url,
            "last_synced_at": envelope.last_synced_at,
        })
