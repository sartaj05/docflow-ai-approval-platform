from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView
from django.utils import timezone

from apps.accounts.models import IdentityProvider, SCIMToken, UserRole
from apps.accounts.services.role_permissions import has_role_permission
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.organizations.models import Organization


def is_org_admin(user):
    return has_role_permission(user, "organizations.manage")


class IdentityProviderConfigView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        providers = IdentityProvider.objects.filter(organization=organization, is_active=True)
        return Response([
            {
                "id": item.pk,
                "name": item.name,
                "issuer_url": item.issuer_url,
                "client_id": item.client_id,
                "scopes": item.scopes,
                "default_role": item.default_role,
                "auto_provision_users": item.auto_provision_users,
            }
            for item in providers
        ])

    def post(self, request):
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage SSO providers."}, status=403)
        organization = get_user_organization(request.user)
        if request.user.is_superuser:
            organization = Organization.objects.filter(
                pk=request.data.get("organization_id"),
                is_active=True,
            ).first()
        if not organization:
            return Response({"detail": "An active organization is required."}, status=400)
        required = ["name", "issuer_url", "client_id", "client_secret"]
        missing = [field for field in required if not request.data.get(field)]
        if missing:
            return Response({"detail": f"Missing fields: {', '.join(missing)}."}, status=400)
        provider = IdentityProvider.objects.create(
            organization=organization,
            name=request.data["name"],
            issuer_url=request.data["issuer_url"].rstrip("/"),
            client_id=request.data["client_id"],
            client_secret=request.data["client_secret"],
            scopes=request.data.get("scopes", "openid email profile"),
            default_role=request.data.get("default_role", UserRole.STAFF),
            auto_provision_users=request.data.get("auto_provision_users", True),
        )
        return Response({"id": provider.pk, "name": provider.name, "client_secret_configured": True}, status=201)


class SCIMTokenView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage SCIM tokens."}, status=403)
        organization = get_user_organization(request.user)
        tokens = SCIMToken.objects.filter(organization=organization)
        return Response([
            {
                "id": item.pk,
                "name": item.name,
                "token_prefix": item.token_prefix,
                "is_active": item.is_active,
                "last_used_at": item.last_used_at,
                "created_at": item.created_at,
            }
            for item in tokens
        ])

    def post(self, request):
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage SCIM tokens."}, status=403)
        organization = get_user_organization(request.user)
        name = (request.data.get("name") or "SCIM provisioning").strip()
        token, raw_token = SCIMToken.issue(
            organization=organization,
            name=name,
            created_by=request.user,
        )
        return Response({"id": token.pk, "name": token.name, "token": raw_token}, status=201)

    def delete(self, request):
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage SCIM tokens."}, status=403)
        token = SCIMToken.objects.filter(
            pk=request.data.get("id"),
            organization=get_user_organization(request.user),
        ).first()
        if not token:
            return Response({"detail": "SCIM token not found."}, status=404)
        token.revoked_at = timezone.now()
        token.save(update_fields=["revoked_at"])
        return Response(status=204)
