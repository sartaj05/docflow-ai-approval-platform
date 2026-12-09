from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.identity_views import is_org_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.organizations.models import OrganizationEncryptionKey
from apps.organizations.services.tenant_keys import get_active_key, rotate_key


def _key_data(key):
    return {
        "id": key.pk,
        "version": key.version,
        "is_active": key.is_active,
        "created_at": key.created_at,
        "retired_at": key.retired_at,
    }


class TenantEncryptionKeyView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage encryption keys."}, status=403)
        organization = get_user_organization(request.user)
        get_active_key(organization)
        keys = OrganizationEncryptionKey.objects.filter(organization=organization)
        return Response([_key_data(key) for key in keys])

    def post(self, request):
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can rotate encryption keys."}, status=403)
        organization = get_user_organization(request.user)
        key = rotate_key(organization, created_by=request.user)
        return Response(_key_data(key), status=201)
