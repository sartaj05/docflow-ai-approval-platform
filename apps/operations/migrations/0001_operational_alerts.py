from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):
    dependencies = [
        migrations.swappable_dependency(settings.AUTH_USER_MODEL),
        ("organizations", "0003_organization_certificate_footer_text_and_more"),
    ]

    operations = [
        migrations.CreateModel(
            name="OperationalAlertRule",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("name", models.CharField(max_length=150)),
                ("metric", models.CharField(choices=[("FAILED_DOCUMENTS", "Failed document processing"), ("OVERDUE_APPROVALS", "Overdue approvals"), ("AI_REVIEW_BACKLOG", "AI review backlog")], max_length=40)),
                ("threshold", models.PositiveIntegerField(default=1)),
                ("cooldown_minutes", models.PositiveIntegerField(default=60)),
                ("is_active", models.BooleanField(default=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("created_by", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="created_operational_alert_rules", to=settings.AUTH_USER_MODEL)),
                ("organization", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="operational_alert_rules", to="organizations.organization")),
            ],
            options={"ordering": ["name"], "unique_together": {("organization", "name")}},
        ),
        migrations.CreateModel(
            name="OperationalAlertEvent",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("measured_value", models.PositiveIntegerField()),
                ("message", models.TextField()),
                ("triggered_at", models.DateTimeField(auto_now_add=True)),
                ("acknowledged_at", models.DateTimeField(blank=True, null=True)),
                ("rule", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="events", to="operations.operationalalertrule")),
            ],
            options={"ordering": ["-triggered_at"]},
        ),
        migrations.AddIndex(model_name="operationalalertevent", index=models.Index(fields=["rule", "triggered_at"], name="operations_rule_id_199b2a_idx")),
        migrations.AddIndex(model_name="operationalalertevent", index=models.Index(fields=["acknowledged_at"], name="operations_acknow_9dd0c9_idx")),
    ]
