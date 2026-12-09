from django.db import migrations, models


def copy_parent_scan_state(apps, schema_editor):
    DocumentAttachmentVersion = apps.get_model("documents", "DocumentAttachmentVersion")
    for version in DocumentAttachmentVersion.objects.select_related("attachment"):
        attachment = version.attachment
        version.virus_scan_status = attachment.virus_scan_status
        version.virus_scan_message = attachment.virus_scan_message
        version.virus_scanned_at = attachment.virus_scanned_at
        version.save(
            update_fields=[
                "virus_scan_status",
                "virus_scan_message",
                "virus_scanned_at",
            ]
        )


class Migration(migrations.Migration):
    dependencies = [
        ("documents", "0011_rename_documents_d_request_981d72_idx_documents_d_request_37bd63_idx"),
    ]

    operations = [
        migrations.AddField(
            model_name="documentattachmentversion",
            name="virus_scan_status",
            field=models.CharField(
                choices=[
                    ("PENDING", "Pending"),
                    ("SCANNING", "Scanning"),
                    ("CLEAN", "Clean"),
                    ("INFECTED", "Infected"),
                    ("ERROR", "Scan Error"),
                ],
                db_index=True,
                default="PENDING",
                max_length=20,
            ),
        ),
        migrations.AddField(
            model_name="documentattachmentversion",
            name="virus_scan_message",
            field=models.TextField(blank=True),
        ),
        migrations.AddField(
            model_name="documentattachmentversion",
            name="virus_scanned_at",
            field=models.DateTimeField(blank=True, null=True),
        ),
        migrations.RunPython(copy_parent_scan_state, migrations.RunPython.noop),
    ]
