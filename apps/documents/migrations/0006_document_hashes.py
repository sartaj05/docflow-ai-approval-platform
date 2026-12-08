from django.db import migrations, models
from django.db.models import Q


class Migration(migrations.Migration):

    dependencies = [
        ("documents", "0005_documentattachment_processing_status_and_more"),
    ]

    operations = [
        migrations.AddField(
            model_name="documentattachment",
            name="file_sha256",
            field=models.CharField(blank=True, db_index=True, default="", max_length=64),
        ),
        migrations.AddField(
            model_name="documentattachmentversion",
            name="file_sha256",
            field=models.CharField(blank=True, db_index=True, default="", max_length=64),
        ),
        migrations.AddConstraint(
            model_name="documentattachment",
            constraint=models.UniqueConstraint(
                condition=~Q(file_sha256=""),
                fields=("request", "file_sha256"),
                name="unique_request_document_hash",
            ),
        ),
    ]
