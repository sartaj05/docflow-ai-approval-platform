from django.utils import timezone
from django.utils.dateparse import parse_datetime
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import APIKey, ServiceAccount
from apps.api.permissions import HasActiveWorkspace, get_user_organization


ALLOWED_SCOPES = {
    "requests.read",
    "requests.write",
    "documents.read",
    "documents.write",
    "webhooks.manage",
}


def _is_admin(user):
    return user.is_superuser or getattr(getattr(user, "profile", None), "role", "") == "ORG_ADMIN"


def _parse_scopes(request):
    scopes = list(request.data.get("scopes") or ["requests.read"])
    if not set(scopes).issubset(ALLOWED_SCOPES | {"*"}):
        raise ValueError("One or more scopes are not supported.")
    return scopes


class ServiceAccountView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not _is_admin(request.user):
            return Response({"detail": "Only organization admins can manage service accounts."}, status=403)
        accounts = ServiceAccount.objects.filter(
            organization=get_user_organization(request.user)
        ).prefetch_related("api_keys")
        return Response([
            {
                "id": account.pk,
                "name": account.name,
                "description": account.description,
                "is_active": account.is_active,
                "keys": [
                    {
                        "id": key.pk,
                        "prefix": key.prefix,
                        "scopes": key.scopes,
                        "is_active": key.is_active,
                        "expires_at": key.expires_at,
                        "last_used_at": key.last_used_at,
                    }
                    for key in account.api_keys.all()
                ],
            }
            for account in accounts
        ])

    def post(self, request):
        if not _is_admin(request.user):
            return Response({"detail": "Only organization admins can manage service accounts."}, status=403)
        name = str(request.data.get("name", "")).strip()
        if not name:
            return Response({"detail": "name is required."}, status=400)
        try:
            scopes = _parse_scopes(request)
        except ValueError as exc:
            return Response({"detail": str(exc)}, status=400)
        account = ServiceAccount.objects.create(
            organization=get_user_organization(request.user),
            name=name,
            description=str(request.data.get("description", "")),
            created_by=request.user,
        )
        expires_at = parse_datetime(request.data["expires_at"]) if request.data.get("expires_at") else None
        key, raw_key = APIKey.issue(service_account=account, scopes=scopes, expires_at=expires_at)
        return Response({
            "id": account.pk,
            "name": account.name,
            "api_key": raw_key,
            "key_id": key.pk,
            "scopes": key.scopes,
        }, status=201)


class ServiceAccountKeyView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, account_pk):
        if not _is_admin(request.user):
            return Response({"detail": "Only organization admins can manage service accounts."}, status=403)
        account = ServiceAccount.objects.filter(
            pk=account_pk,
            organization=get_user_organization(request.user),
            is_active=True,
        ).first()
        if not account:
            return Response({"detail": "Service account not found."}, status=404)
        try:
            scopes = _parse_scopes(request)
        except ValueError as exc:
            return Response({"detail": str(exc)}, status=400)
        key, raw_key = APIKey.issue(service_account=account, scopes=scopes)
        return Response({"key_id": key.pk, "api_key": raw_key, "scopes": key.scopes}, status=201)

    def delete(self, request, account_pk):
        if not _is_admin(request.user):
            return Response({"detail": "Only organization admins can manage service accounts."}, status=403)
        key = APIKey.objects.filter(
            pk=request.data.get("key_id"),
            service_account__pk=account_pk,
            service_account__organization=get_user_organization(request.user),
            revoked_at__isnull=True,
        ).first()
        if not key:
            return Response({"detail": "Active API key not found."}, status=404)
        key.revoked_at = timezone.now()
        key.save(update_fields=["revoked_at"])
        return Response({"revoked": True})
