from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):
    dependencies = [
        ("documents", "0007_documentattachment_virus_scan"),
        ("approvals", "0014_requesttemplate"),
    ]

    operations = [
        migrations.CreateModel(
            name="DocumentBundle",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("name", models.CharField(max_length=150)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("created_by", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="created_document_bundles", to=settings.AUTH_USER_MODEL)),
                ("request", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="document_bundles", to="approvals.documentrequest")),
            ],
            options={"ordering": ["-created_at"]},
        ),
        migrations.AddIndex(
            model_name="documentbundle",
            index=models.Index(fields=["request", "created_at"], name="documents_d_request_981d72_idx"),
        ),
        migrations.AddField(
            model_name="documentattachment",
            name="bundle",
            field=models.ForeignKey(
                blank=True,
                null=True,
                on_delete=django.db.models.deletion.SET_NULL,
                related_name="attachments",
                to="documents.documentbundle",
            ),
        ),
    ]
