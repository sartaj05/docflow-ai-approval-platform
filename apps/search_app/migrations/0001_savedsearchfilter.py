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
            name="SavedSearchFilter",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("name", models.CharField(max_length=100)),
                ("filters", models.JSONField(default=dict)),
                ("is_shared", models.BooleanField(default=False)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("updated_at", models.DateTimeField(auto_now=True)),
                ("organization", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="saved_search_filters", to="organizations.organization")),
                ("user", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="saved_search_filters", to=settings.AUTH_USER_MODEL)),
            ],
            options={
                "ordering": ["name"],
                "unique_together": {("user", "organization", "name")},
            },
        ),
        migrations.AddIndex(model_name="savedsearchfilter", index=models.Index(fields=["user", "organization"], name="search_app_user_id_1b3f02_idx")),
        migrations.AddIndex(model_name="savedsearchfilter", index=models.Index(fields=["organization", "is_shared"], name="search_app_organiz_49d8b3_idx")),
    ]
