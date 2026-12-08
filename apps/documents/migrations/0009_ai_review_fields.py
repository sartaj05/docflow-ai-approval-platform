from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):
    dependencies = [("documents", "0008_documentbundle_attachment_bundle")]

    operations = [
        migrations.AddField(
            model_name="documentattachment",
            name="ai_confidence",
            field=models.FloatField(blank=True, help_text="Normalized AI confidence score between 0 and 1.", null=True),
        ),
        migrations.AddField(
            model_name="documentattachment",
            name="ai_review_note",
            field=models.TextField(blank=True),
        ),
        migrations.AddField(
            model_name="documentattachment",
            name="ai_review_status",
            field=models.CharField(choices=[("NOT_REQUIRED", "Not Required"), ("PENDING", "Pending Human Review"), ("APPROVED", "Approved by Reviewer"), ("REJECTED", "Rejected by Reviewer")], db_index=True, default="NOT_REQUIRED", max_length=20),
        ),
        migrations.AddField(
            model_name="documentattachment",
            name="ai_reviewed_at",
            field=models.DateTimeField(blank=True, null=True),
        ),
        migrations.AddField(
            model_name="documentattachment",
            name="ai_reviewed_by",
            field=models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="reviewed_ai_documents", to=settings.AUTH_USER_MODEL),
        ),
    ]
