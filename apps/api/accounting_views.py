from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.identity_views import is_org_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.approvals.models import DocumentRequest
from apps.integrations.models import AccountingIntegration, AccountingProvider
from apps.integrations.services.accounting_connector import AccountingSyncError, sync_document_request
from apps.integrations.services.webhook_service import validate_webhook_url


def _integration_data(item):
    return {
        "id": item.pk,
        "name": item.name,
        "provider": item.provider,
        "base_url": item.base_url,
        "account_id": item.account_id,
        "is_active": item.is_active,
        "last_synced_at": item.last_synced_at,
        "last_sync_status": item.last_sync_status,
        "last_sync_error": item.last_sync_error,
        "access_token_configured": bool(item.access_token),
    }


class AccountingIntegrationView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage accounting integrations."}, status=403)
        organization = get_user_organization(request.user)
        return Response([_integration_data(item) for item in AccountingIntegration.objects.filter(organization=organization)])

    def post(self, request):
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage accounting integrations."}, status=403)
        organization = get_user_organization(request.user)
        provider = str(request.data.get("provider", "")).upper()
        name = str(request.data.get("name", "")).strip()
        base_url = str(request.data.get("base_url", "")).strip().rstrip("/")
        token = str(request.data.get("access_token", ""))
        if provider not in AccountingProvider.values or not name or not base_url or not token:
            return Response({"detail": "name, provider, base_url, and access_token are required."}, status=400)
        try:
            validate_webhook_url(base_url)
        except ValueError as error:
            return Response({"detail": str(error)}, status=400)
        integration = AccountingIntegration.objects.create(
            organization=organization,
            name=name,
            provider=provider,
            base_url=base_url,
            access_token=token,
            account_id=str(request.data.get("account_id", "")),
            created_by=request.user,
        )
        return Response(_integration_data(integration), status=201)


class AccountingIntegrationSyncView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, pk):
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can sync accounting integrations."}, status=403)
        organization = get_user_organization(request.user)
        integration = AccountingIntegration.objects.filter(pk=pk, organization=organization, is_active=True).first()
        if not integration:
            return Response({"detail": "Accounting integration not found."}, status=404)
        document_request = DocumentRequest.objects.filter(
            pk=request.data.get("request_id"),
            organization=organization,
        ).first()
        if not document_request:
            return Response({"detail": "request_id must identify a request in this organization."}, status=400)
        try:
            job = sync_document_request(
                integration,
                document_request,
                idempotency_key=request.data.get("idempotency_key") or None,
            )
        except AccountingSyncError as error:
            return Response({"detail": str(error)}, status=502)
        return Response({
            "job_id": job.pk,
            "status": job.status,
            "external_id": job.external_id,
            "response": job.response,
        })
