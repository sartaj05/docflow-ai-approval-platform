import uuid

import django.db.models.deletion
from django.conf import settings
from django.db import migrations, models


class Migration(migrations.Migration):

    initial = True

    dependencies = [
        ("organizations", "0003_organization_certificate_footer_text_and_more"),
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.CreateModel(
            name="WebhookEndpoint",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("name", models.CharField(max_length=150)),
                ("url", models.URLField(max_length=500)),
                ("secret", models.CharField(max_length=255)),
                ("events", models.JSONField(blank=True, default=list)),
                ("is_active", models.BooleanField(default=True)),
                ("last_delivery_at", models.DateTimeField(blank=True, null=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("created_by", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="created_webhook_endpoints", to=settings.AUTH_USER_MODEL)),
                ("organization", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="webhook_endpoints", to="organizations.organization")),
            ],
            options={
                "ordering": ["name"],
                "unique_together": {("organization", "name")},
            },
        ),
        migrations.CreateModel(
            name="WebhookDelivery",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("event_id", models.UUIDField(default=uuid.uuid4, editable=False, unique=True)),
                ("event_type", models.CharField(max_length=80)),
                ("payload", models.JSONField(default=dict)),
                ("status", models.CharField(choices=[("PENDING", "Pending"), ("RETRYING", "Retrying"), ("SENT", "Sent"), ("FAILED", "Failed"), ("SKIPPED", "Skipped")], default="PENDING", max_length=20)),
                ("attempt_count", models.PositiveIntegerField(default=0)),
                ("response_status", models.PositiveIntegerField(blank=True, null=True)),
                ("response_body", models.TextField(blank=True)),
                ("error_message", models.TextField(blank=True)),
                ("next_retry_at", models.DateTimeField(blank=True, null=True)),
                ("delivered_at", models.DateTimeField(blank=True, null=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("endpoint", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="deliveries", to="integrations.webhookendpoint")),
            ],
            options={"ordering": ["-created_at"]},
        ),
        migrations.AddIndex(model_name="webhookendpoint", index=models.Index(fields=["organization", "is_active"], name="integrations_organization_6a1d3a_idx")),
        migrations.AddIndex(model_name="webhookendpoint", index=models.Index(fields=["url"], name="integrations_url_7b3d0d_idx")),
        migrations.AddIndex(model_name="webhookdelivery", index=models.Index(fields=["event_type", "status"], name="integrations_event_t_38d1e7_idx")),
        migrations.AddIndex(model_name="webhookdelivery", index=models.Index(fields=["status", "created_at"], name="integrations_status_8814ab_idx")),
        migrations.AddIndex(model_name="webhookdelivery", index=models.Index(fields=["endpoint", "created_at"], name="integrations_endpoint_3e98ec_idx")),
    ]
