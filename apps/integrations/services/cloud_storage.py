from datetime import datetime

import requests
from django.utils import timezone

from apps.integrations.models import CloudStorageProvider, CloudStorageSyncItem


class CloudStorageSyncError(RuntimeError):
    pass


def _request_config(connection):
    headers = {"Authorization": f"Bearer {connection.get_access_token()}"}
    if connection.provider == CloudStorageProvider.GOOGLE_DRIVE:
        url = "https://www.googleapis.com/drive/v3/files"
        params = {
            "pageSize": 1000,
            "fields": "files(id,name,mimeType,webViewLink,size,md5Checksum,modifiedTime,trashed)",
            "q": "trashed = false",
        }
        if connection.root_folder_id:
            params["q"] = f"'{connection.root_folder_id}' in parents and trashed = false"
        return url, headers, params
    if connection.provider == CloudStorageProvider.ONEDRIVE:
        suffix = f"/items/{connection.root_folder_id}/children" if connection.root_folder_id else "/root/children"
        return f"https://graph.microsoft.com/v1.0/me/drive{suffix}", headers, {"$top": "999"}
    if not connection.site_id or not connection.drive_id:
        raise CloudStorageSyncError("SharePoint connections require site_id and drive_id.")
    return (
        f"https://graph.microsoft.com/v1.0/sites/{connection.site_id}/drives/{connection.drive_id}/root/children",
        headers,
        {"$top": "999"},
    )


def _parse_modified(value):
    if not value:
        return None
    parsed = datetime.fromisoformat(str(value).replace("Z", "+00:00"))
    return parsed if timezone.is_aware(parsed) else timezone.make_aware(parsed)


def _normalize(connection, item):
    if connection.provider == CloudStorageProvider.GOOGLE_DRIVE:
        return {
            "external_id": item["id"], "name": item.get("name", ""),
            "mime_type": item.get("mimeType", ""), "remote_url": item.get("webViewLink", ""),
            "checksum": item.get("md5Checksum", ""),
            "size": int(item["size"]) if item.get("size") else None,
            "modified_at": _parse_modified(item.get("modifiedTime")),
        }
    file_data = item.get("file", {})
    return {
        "external_id": item["id"], "name": item.get("name", ""),
        "mime_type": file_data.get("mimeType", ""),
        "remote_url": item.get("webUrl", ""),
        "checksum": (item.get("file", {}).get("hashes", {}) or {}).get("quickXorHash", ""),
        "size": item.get("size"),
        "modified_at": _parse_modified(item.get("lastModifiedDateTime")),
    }


def sync_connection(connection):
    url, headers, params = _request_config(connection)
    response = requests.get(url, headers=headers, params=params, timeout=20)
    if response.status_code >= 400:
        raise CloudStorageSyncError(f"Cloud storage returned HTTP {response.status_code}.")
    payload = response.json()
    raw_items = payload.get("files", []) if connection.provider == CloudStorageProvider.GOOGLE_DRIVE else payload.get("value", [])
    now = timezone.now()
    seen = []
    for raw_item in raw_items:
        if raw_item.get("folder") or raw_item.get("mimeType") == "application/vnd.google-apps.folder":
            continue
        values = _normalize(connection, raw_item)
        item, _ = CloudStorageSyncItem.objects.update_or_create(
            connection=connection,
            external_id=values.pop("external_id"),
            defaults={**values, "is_available": True, "last_seen_at": now},
        )
        seen.append(item.pk)
    connection.last_synced_at = now
    connection.last_sync_status = "SUCCESS"
    connection.last_sync_error = ""
    connection.save(update_fields=["last_synced_at", "last_sync_status", "last_sync_error", "updated_at"])
    return {"connection_id": connection.pk, "items_seen": len(seen), "item_ids": seen}
