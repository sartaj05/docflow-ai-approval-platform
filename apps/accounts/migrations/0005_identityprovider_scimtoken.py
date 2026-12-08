from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):
    dependencies = [
        ("accounts", "0004_userprofile_signature_enabled_and_more"),
        ("organizations", "0003_organization_certificate_footer_text_and_more"),
    ]

    operations = [
        migrations.CreateModel(
            name="IdentityProvider",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("name", models.CharField(max_length=120)),
                ("issuer_url", models.URLField(max_length=500)),
                ("client_id", models.CharField(max_length=255)),
                ("client_secret", models.CharField(max_length=255)),
                ("scopes", models.CharField(default="openid email profile", max_length=255)),
                ("default_role", models.CharField(choices=[("SUPER_ADMIN", "Super Admin"), ("ORG_ADMIN", "Organization Admin"), ("DEPARTMENT_HEAD", "Department Head"), ("STAFF", "Staff/User"), ("APPROVER", "Approver"), ("AUDITOR", "Auditor")], default="STAFF", max_length=30)),
                ("auto_provision_users", models.BooleanField(default=True)),
                ("is_active", models.BooleanField(default=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("organization", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="identity_providers", to="organizations.organization")),
            ],
            options={"ordering": ["name"], "unique_together": {("organization", "name")}},
        ),
        migrations.CreateModel(
            name="SCIMToken",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("name", models.CharField(max_length=120)),
                ("token_prefix", models.CharField(max_length=12)),
                ("token_hash", models.CharField(max_length=64, unique=True)),
                ("last_used_at", models.DateTimeField(blank=True, null=True)),
                ("revoked_at", models.DateTimeField(blank=True, null=True)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("created_by", models.ForeignKey(blank=True, null=True, on_delete=django.db.models.deletion.SET_NULL, related_name="created_scim_tokens", to=settings.AUTH_USER_MODEL)),
                ("organization", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="scim_tokens", to="organizations.organization")),
            ],
            options={"ordering": ["-created_at"]},
        ),
    ]
