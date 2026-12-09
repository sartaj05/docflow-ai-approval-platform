import django.db.models.deletion
from django.conf import settings
from django.db import migrations, models
import django.utils.timezone


class Migration(migrations.Migration):
    dependencies = [
        ("organizations", "0003_organization_certificate_footer_text_and_more"),
        ("reports", "0004_electronicsignaturerequest"),
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
    ]

    operations = [
        migrations.CreateModel(
            name="ScheduledReport",
            fields=[
                (
                    "id",
                    models.BigAutoField(
                        auto_created=True,
                        primary_key=True,
                        serialize=False,
                        verbose_name="ID",
                    ),
                ),
                (
                    "name",
                    models.CharField(max_length=150),
                ),
                (
                    "report_type",
                    models.CharField(
                        choices=[
                            ("REQUESTS", "Approval requests"),
                            ("ANALYTICS", "Approval analytics"),
                        ],
                        default="REQUESTS",
                        max_length=20,
                    ),
                ),
                (
                    "frequency",
                    models.CharField(
                        choices=[
                            ("DAILY", "Daily"),
                            ("WEEKLY", "Weekly"),
                            ("MONTHLY", "Monthly"),
                        ],
                        default="WEEKLY",
                        max_length=20,
                    ),
                ),
                ("recipient_emails", models.JSONField(default=list)),
                ("filters", models.JSONField(blank=True, default=dict)),
                (
                    "next_run_at",
                    models.DateTimeField(default=django.utils.timezone.now),
                ),
                ("last_run_at", models.DateTimeField(blank=True, null=True)),
                ("last_status", models.CharField(blank=True, max_length=20)),
                ("last_error", models.TextField(blank=True)),
                ("is_active", models.BooleanField(default=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                (
                    "created_by",
                    models.ForeignKey(
                        blank=True,
                        null=True,
                        on_delete=django.db.models.deletion.SET_NULL,
                        related_name="created_scheduled_reports",
                        to=settings.AUTH_USER_MODEL,
                    ),
                ),
                (
                    "organization",
                    models.ForeignKey(
                        on_delete=django.db.models.deletion.CASCADE,
                        related_name="scheduled_reports",
                        to="organizations.organization",
                    ),
                ),
            ],
            options={
                "ordering": ["next_run_at", "name"],
                "indexes": [
                    models.Index(
                        fields=["organization", "is_active", "next_run_at"],
                        name="reports_sch_organiz_82164a_idx",
                    ),
                    models.Index(
                        fields=["last_status"],
                        name="reports_sch_last_st_64cfa9_idx",
                    ),
                ],
            },
        ),
    ]
