from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):
    dependencies = [("integrations", "0003_webhookdelivery_idempotency_key_and_more")]

    operations = [
        migrations.CreateModel(
            name="CloudStorageConnection",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("name", models.CharField(max_length=150)),
                ("provider", models.CharField(choices=[("GOOGLE_DRIVE", "Google Drive"), ("ONEDRIVE", "OneDrive"), ("SHAREPOINT", "SharePoint")], max_length=20)),
                ("access_token", models.CharField(max_length=4096)),
                ("refresh_token", models.CharField(blank=True, default="", max_length=4096)),
                ("root_folder_id", models.CharField(blank=True, default="", max_length=255)),
                ("site_id", models.CharField(blank=True, default="", max_length=255)),
                ("drive_id", models.CharField(blank=True, default="", max_length=255)),
                ("is_active", models.BooleanField(default=True)),
                ("last_synced_at", models.DateTimeField(blank=True, null=True)),
                ("last_sync_status", models.CharField(blank=True, max_length=20)),
                ("last_sync_error", models.TextField(blank=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("created_by", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="created_cloud_storage_connections", to=settings.AUTH_USER_MODEL)),
                ("organization", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="cloud_storage_connections", to="organizations.organization")),
            ],
            options={"ordering": ["name"], "indexes": [models.Index(fields=["organization", "provider", "is_active"], name="integrations_cl_org_id_1a3f6b_idx")], "constraints": [models.UniqueConstraint(fields=("organization", "name"), name="integrations_cloud_org_name_uniq")]},
        ),
        migrations.CreateModel(
            name="CloudStorageSyncItem",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("external_id", models.CharField(max_length=500)),
                ("name", models.CharField(max_length=255)),
                ("mime_type", models.CharField(blank=True, max_length=255)),
                ("remote_url", models.URLField(blank=True, max_length=1000)),
                ("checksum", models.CharField(blank=True, max_length=255)),
                ("size", models.PositiveBigIntegerField(blank=True, null=True)),
                ("modified_at", models.DateTimeField(blank=True, null=True)),
                ("is_available", models.BooleanField(default=True)),
                ("last_seen_at", models.DateTimeField(auto_now=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("connection", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="items", to="integrations.cloudstorageconnection")),
            ],
            options={"ordering": ["name"], "indexes": [models.Index(fields=["connection", "is_available"], name="integrations_cl_conn_id_89d4c0_idx")], "constraints": [models.UniqueConstraint(fields=("connection", "external_id"), name="integrations_cloud_item_uniq")]},
        ),
    ]
