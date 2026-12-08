from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("documents", "0006_document_hashes"),
    ]

    operations = [
        migrations.AddField(
            model_name="documentattachment",
            name="virus_scan_message",
            field=models.TextField(blank=True),
        ),
        migrations.AddField(
            model_name="documentattachment",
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
            model_name="documentattachment",
            name="virus_scanned_at",
            field=models.DateTimeField(blank=True, null=True),
        ),
    ]
