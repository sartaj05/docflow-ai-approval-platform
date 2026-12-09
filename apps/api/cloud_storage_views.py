from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.identity_views import is_org_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.integrations.models import CloudStorageConnection, CloudStorageProvider
from apps.integrations.services.cloud_storage import CloudStorageSyncError, sync_connection


def _connection_data(connection, include_items=False):
    data = {
        "id": connection.pk, "name": connection.name, "provider": connection.provider,
        "root_folder_id": connection.root_folder_id, "site_id": connection.site_id,
        "drive_id": connection.drive_id, "is_active": connection.is_active,
        "last_synced_at": connection.last_synced_at,
        "last_sync_status": connection.last_sync_status,
        "last_sync_error": connection.last_sync_error,
    }
    if include_items:
        data["items"] = [
            {"id": item.pk, "external_id": item.external_id, "name": item.name, "mime_type": item.mime_type, "remote_url": item.remote_url, "size": item.size, "modified_at": item.modified_at, "is_available": item.is_available}
            for item in connection.items.all()
        ]
    return data


class CloudStorageAccessMixin:
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def organization(self, request):
        if not is_org_admin(request.user):
            return False
        return get_user_organization(request.user)


class CloudStorageConnectionView(CloudStorageAccessMixin, APIView):
    def get(self, request):
        organization = self.organization(request)
        if organization is False:
            return Response({"detail": "Only organization admins can manage storage integrations."}, status=403)
        return Response([_connection_data(connection) for connection in CloudStorageConnection.objects.filter(organization=organization)])

    def post(self, request):
        organization = self.organization(request)
        if organization is False:
            return Response({"detail": "Only organization admins can manage storage integrations."}, status=403)
        provider = str(request.data.get("provider", "")).upper()
        if provider not in CloudStorageProvider.values:
            return Response({"detail": "Unsupported storage provider."}, status=400)
        if not request.data.get("name") or not request.data.get("access_token"):
            return Response({"detail": "name and access_token are required."}, status=400)
        connection = CloudStorageConnection.objects.create(
            organization=organization, created_by=request.user,
            name=str(request.data["name"]).strip(), provider=provider,
            access_token=str(request.data["access_token"]),
            refresh_token=str(request.data.get("refresh_token", "")),
            root_folder_id=str(request.data.get("root_folder_id", "")),
            site_id=str(request.data.get("site_id", "")),
            drive_id=str(request.data.get("drive_id", "")),
        )
        return Response(_connection_data(connection), status=201)


class CloudStorageSyncView(CloudStorageAccessMixin, APIView):
    def post(self, request, pk):
        organization = self.organization(request)
        if organization is False:
            return Response({"detail": "Only organization admins can sync storage integrations."}, status=403)
        connection = CloudStorageConnection.objects.filter(pk=pk, organization=organization, is_active=True).first()
        if not connection:
            return Response({"detail": "Storage connection not found."}, status=404)
        try:
            result = sync_connection(connection)
        except CloudStorageSyncError as error:
            connection.last_sync_status = "FAILED"
            connection.last_sync_error = str(error)
            connection.save(update_fields=["last_sync_status", "last_sync_error", "updated_at"])
            return Response({"detail": str(error)}, status=502)
        connection.refresh_from_db()
        return Response({**result, "connection": _connection_data(connection, include_items=True)})
