import apps.approvals.models
import django.db.models.deletion
from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [
        (
            "approvals",
            "0015_rename_approvals_re_organiz_4f7f83_idx_approvals_r_organiz_39e9e2_idx_and_more",
        ),
    ]

    operations = [
        migrations.CreateModel(
            name="ApprovalBusinessCalendar",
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
                ("name", models.CharField(max_length=120)),
                ("timezone", models.CharField(default="UTC", max_length=64)),
                ("workday_start", models.TimeField(default="09:00:00")),
                ("workday_end", models.TimeField(default="17:00:00")),
                (
                    "working_days",
                    models.JSONField(
                        default=apps.approvals.models.default_working_days
                    ),
                ),
                ("is_active", models.BooleanField(default=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                (
                    "organization",
                    models.ForeignKey(
                        on_delete=django.db.models.deletion.CASCADE,
                        related_name="approval_business_calendars",
                        to="organizations.organization",
                    ),
                ),
            ],
            options={
                "ordering": ["name"],
                "unique_together": {("organization", "name")},
                "indexes": [
                    models.Index(
                        fields=["organization", "is_active"],
                        name="approvals_a_organiz_ed548d_idx",
                    ),
                ],
            },
        ),
        migrations.CreateModel(
            name="ApprovalBusinessHoliday",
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
                ("date", models.DateField()),
                ("name", models.CharField(max_length=120)),
                (
                    "calendar",
                    models.ForeignKey(
                        on_delete=django.db.models.deletion.CASCADE,
                        related_name="holidays",
                        to="approvals.approvalbusinesscalendar",
                    ),
                ),
            ],
            options={
                "ordering": ["date"],
                "unique_together": {("calendar", "date")},
                "indexes": [
                    models.Index(
                        fields=["calendar", "date"],
                        name="approvals_a_calenda_00e1eb_idx",
                    ),
                ],
            },
        ),
        migrations.AddField(
            model_name="approvalworkflow",
            name="business_calendar",
            field=models.ForeignKey(
                blank=True,
                help_text="Optional business calendar for timezone-aware SLA deadlines.",
                null=True,
                on_delete=django.db.models.deletion.SET_NULL,
                related_name="workflows",
                to="approvals.approvalbusinesscalendar",
            ),
        ),
    ]
