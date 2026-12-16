import django.db.models.deletion
import django.utils.timezone
from django.conf import settings
from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        ("organizations", "0009_organizationfeatureflag_organizationplatformsettings"),
        ("reports", "0006_signatureproviderconfig_externalsignatureenvelope_and_more"),
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.CreateModel(
            name="ScheduledReportExecution",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("status", models.CharField(choices=[("RUNNING", "Running"), ("SENT", "Sent"), ("FAILED", "Failed")], db_index=True, default="RUNNING", max_length=20)),
                ("filename", models.CharField(blank=True, max_length=255)),
                ("file_size", models.PositiveIntegerField(default=0)),
                ("file_sha256", models.CharField(blank=True, default="", max_length=64)),
                ("recipient_count", models.PositiveIntegerField(default=0)),
                ("error_message", models.TextField(blank=True)),
                ("started_at", models.DateTimeField(default=django.utils.timezone.now)),
                ("completed_at", models.DateTimeField(blank=True, null=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("organization", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="scheduled_report_executions", to="organizations.organization")),
                ("schedule", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="executions", to="reports.scheduledreport")),
            ],
            options={
                "ordering": ["-started_at", "-pk"],
                "indexes": [
                    models.Index(fields=["schedule", "started_at"], name="reports_sch_schedul_be58b3_idx"),
                    models.Index(fields=["organization", "status", "started_at"], name="reports_sch_organiz_27cbd8_idx"),
                ],
            },
        ),
        migrations.CreateModel(
            name="ReportDownloadLog",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("report_type", models.CharField(max_length=40)),
                ("filename", models.CharField(max_length=255)),
                ("filters", models.JSONField(blank=True, default=dict)),
                ("file_size", models.PositiveIntegerField(default=0)),
                ("file_sha256", models.CharField(blank=True, default="", max_length=64)),
                ("downloaded_at", models.DateTimeField(db_index=True, default=django.utils.timezone.now)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("organization", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="report_downloads", to="organizations.organization")),
                ("scheduled_report", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="download_logs", to="reports.scheduledreport")),
                ("user", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="report_downloads", to=settings.AUTH_USER_MODEL)),
            ],
            options={
                "ordering": ["-downloaded_at", "-pk"],
                "indexes": [
                    models.Index(fields=["organization", "downloaded_at"], name="reports_rep_organiz_6f2643_idx"),
                    models.Index(fields=["report_type", "downloaded_at"], name="reports_rep_report__22d6f2_idx"),
                ],
            },
        ),
    ]
