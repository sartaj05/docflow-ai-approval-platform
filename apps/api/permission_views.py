from django.utils import timezone
from django.utils.dateparse import parse_datetime
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import DelegatedAdminGrant, ResourceAccessGrant, User
from apps.accounts.services.access_control import is_delegated_admin
from apps.api.identity_views import is_org_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization


def _expires(value):
    if not value:
        return None
    parsed = parse_datetime(str(value))
    if not parsed:
        raise ValueError("expires_at must be an ISO-8601 datetime.")
    return parsed


def _grant_data(grant):
    return {
        "id": grant.pk,
        "user_id": grant.user_id,
        "user_name": grant.user.display_name,
        "resource_type": grant.resource_type,
        "resource_id": grant.resource_id,
        "permissions": grant.permissions,
        "expires_at": grant.expires_at,
        "is_current": grant.is_current,
        "created_at": grant.created_at,
    }


def _delegation_data(grant):
    return {
        "id": grant.pk,
        "delegate_id": grant.delegate_id,
        "delegate_name": grant.delegate.display_name,
        "scopes": grant.scopes,
        "expires_at": grant.expires_at,
        "is_current": grant.is_current,
        "created_at": grant.created_at,
    }


class ResourceGrantView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        if not organization:
            return Response({"detail": "An active organization is required."}, status=400)
        grants = ResourceAccessGrant.objects.filter(organization=organization).select_related("user")
        if not is_delegated_admin(request.user, organization, "resources.manage"):
            grants = grants.filter(user=request.user)
        return Response([_grant_data(grant) for grant in grants])

    def post(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_delegated_admin(request.user, organization, "resources.manage"):
            return Response({"detail": "Resource grant administration is not allowed."}, status=403)
        try:
            user = User.objects.select_related("profile").get(
                pk=request.data.get("user_id"), profile__organization=organization,
            )
            resource_type = str(request.data.get("resource_type", "")).upper()
            if resource_type not in ResourceAccessGrant.ResourceType.values:
                raise ValueError("Unsupported resource_type.")
            resource_id = int(request.data.get("resource_id"))
            permissions = request.data.get("permissions", ["read"])
            if not isinstance(permissions, list) or not permissions:
                raise ValueError("permissions must be a non-empty list.")
            expires_at = _expires(request.data.get("expires_at"))
        except (User.DoesNotExist, TypeError, ValueError) as error:
            return Response({"detail": str(error) or "Invalid grant payload."}, status=400)
        grant = ResourceAccessGrant.objects.create(
            organization=organization, user=user, resource_type=resource_type,
            resource_id=resource_id, permissions=permissions,
            granted_by=request.user, expires_at=expires_at,
        )
        return Response(_grant_data(grant), status=201)


class ResourceGrantRevokeView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, pk):
        organization = get_user_organization(request.user)
        grant = ResourceAccessGrant.objects.filter(pk=pk, organization=organization).first()
        if not grant:
            return Response({"detail": "Grant not found."}, status=404)
        if not is_delegated_admin(request.user, organization, "resources.manage"):
            return Response({"detail": "Resource grant administration is not allowed."}, status=403)
        grant.is_active = False
        grant.revoked_at = timezone.now()
        grant.revoked_by = request.user
        grant.save(update_fields=["is_active", "revoked_at", "revoked_by", "updated_at"])
        return Response(_grant_data(grant))


class DelegatedAdminGrantView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        grants = DelegatedAdminGrant.objects.filter(organization=organization).select_related("delegate")
        if not is_org_admin(request.user):
            grants = grants.filter(delegate=request.user)
        return Response([_delegation_data(grant) for grant in grants])

    def post(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can delegate administration."}, status=403)
        try:
            delegate = User.objects.select_related("profile").get(
                pk=request.data.get("delegate_id"), profile__organization=organization,
            )
            scopes = request.data.get("scopes", ["resources.manage"])
            if not isinstance(scopes, list) or not scopes:
                raise ValueError("scopes must be a non-empty list.")
            expires_at = _expires(request.data.get("expires_at"))
        except (User.DoesNotExist, TypeError, ValueError) as error:
            return Response({"detail": str(error) or "Invalid delegation payload."}, status=400)
        grant = DelegatedAdminGrant.objects.create(
            organization=organization, delegate=delegate,
            granted_by=request.user, scopes=scopes, expires_at=expires_at,
        )
        return Response(_delegation_data(grant), status=201)


class DelegatedAdminGrantRevokeView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, pk):
        organization = get_user_organization(request.user)
        grant = DelegatedAdminGrant.objects.filter(pk=pk, organization=organization).first()
        if not grant:
            return Response({"detail": "Delegated admin grant not found."}, status=404)
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can revoke delegation."}, status=403)
        grant.is_active = False
        grant.revoked_at = timezone.now()
        grant.revoked_by = request.user
        grant.save(update_fields=["is_active", "revoked_at", "revoked_by", "updated_at"])
        return Response(_delegation_data(grant))
