from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [("documents", "0009_ai_review_fields")]

    operations = [
        migrations.AddField(
            model_name="documentattachment",
            name="ocr_language",
            field=models.CharField(blank=True, default="", max_length=100),
        ),
        migrations.AddField(
            model_name="documentattachment",
            name="translated_text",
            field=models.TextField(blank=True),
        ),
        migrations.AddField(
            model_name="documentattachment",
            name="translation_error",
            field=models.TextField(blank=True),
        ),
        migrations.AddField(
            model_name="documentattachment",
            name="translation_language",
            field=models.CharField(blank=True, default="", max_length=20),
        ),
        migrations.AddField(
            model_name="documentattachment",
            name="translation_status",
            field=models.CharField(choices=[("NOT_REQUESTED", "Not Requested"), ("COMPLETED", "Completed"), ("FAILED", "Failed")], default="NOT_REQUESTED", max_length=20),
        ),
    ]
