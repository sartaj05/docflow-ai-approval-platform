from django.db import migrations, models


def backfill_hash_chain(apps, schema_editor):
    AuditLog = apps.get_model("audit", "AuditLog")
    import hashlib
    import json

    previous_by_organization = {}
    for entry in AuditLog.objects.order_by("organization_id", "created_at", "pk"):
        previous_hash = previous_by_organization.get(entry.organization_id, "")
        payload = {
            "organization_id": entry.organization_id,
            "user_id": entry.user_id,
            "action": entry.action,
            "model_name": entry.model_name,
            "object_id": entry.object_id,
            "message": entry.message,
            "ip_address": entry.ip_address,
            "user_agent": entry.user_agent,
            "extra_data": entry.extra_data,
            "previous_hash": previous_hash,
            "created_at": entry.created_at.isoformat() if entry.created_at else None,
        }
        event_hash = hashlib.sha256(
            json.dumps(payload, sort_keys=True, separators=(",", ":"), default=str).encode("utf-8")
        ).hexdigest()
        AuditLog.objects.filter(pk=entry.pk).update(
            previous_hash=previous_hash,
            event_hash=event_hash,
        )
        previous_by_organization[entry.organization_id] = event_hash


class Migration(migrations.Migration):
    dependencies = [("audit", "0002_alter_auditlog_action")]

    operations = [
        migrations.AddField(
            model_name="auditlog",
            name="event_hash",
            field=models.CharField(blank=True, default="", editable=False, max_length=64),
        ),
        migrations.AddField(
            model_name="auditlog",
            name="previous_hash",
            field=models.CharField(blank=True, default="", editable=False, max_length=64),
        ),
        migrations.RunPython(backfill_hash_chain, migrations.RunPython.noop),
    ]
