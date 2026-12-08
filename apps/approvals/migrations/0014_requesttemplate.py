from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):
    dependencies = [("approvals", "0013_workflowstep_fallback_approver")]

    operations = [
        migrations.CreateModel(
            name="RequestTemplate",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("name", models.CharField(max_length=150)),
                ("title", models.CharField(max_length=255)),
                ("category", models.CharField(choices=[("PURCHASE", "Purchase"), ("LEAVE", "Leave"), ("VENDOR_PAYMENT", "Vendor Payment"), ("CONTRACT", "Contract"), ("HR_DOCUMENT", "HR Document"), ("STUDENT_INSTITUTE_REQUEST", "Student/Institute Request"), ("MEDICAL", "Medical"), ("TENDER", "Tender"), ("GENERAL", "General")], default="GENERAL", max_length=40)),
                ("priority", models.CharField(choices=[("LOW", "Low"), ("MEDIUM", "Medium"), ("HIGH", "High"), ("URGENT", "Urgent")], default="MEDIUM", max_length=20)),
                ("description", models.TextField(blank=True)),
                ("is_active", models.BooleanField(default=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("created_by", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="created_request_templates", to=settings.AUTH_USER_MODEL)),
                ("department", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="request_templates", to="departments.department")),
                ("organization", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="request_templates", to="organizations.organization")),
                ("workflow", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="request_templates", to="approvals.approvalworkflow")),
            ],
            options={
                "ordering": ["name"],
                "unique_together": {("organization", "name")},
            },
        ),
        migrations.AddIndex(model_name="requesttemplate", index=models.Index(fields=["organization", "is_active"], name="approvals_re_organiz_4f7f83_idx")),
        migrations.AddIndex(model_name="requesttemplate", index=models.Index(fields=["organization", "category"], name="approvals_re_organiz_50b366_idx")),
    ]
