from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):
    dependencies = [migrations.swappable_dependency(settings.AUTH_USER_MODEL)]

    operations = [
        migrations.CreateModel(
            name="IdempotencyKey",
            fields=[
                ("id", models.BigAutoField(auto_created=True, primary_key=True, serialize=False, verbose_name="ID")),
                ("key", models.CharField(max_length=128)),
                ("method", models.CharField(max_length=10)),
                ("path", models.CharField(max_length=255)),
                ("request_hash", models.CharField(max_length=64)),
                ("status_code", models.PositiveIntegerField()),
                ("response_data", models.JSONField(default=dict)),
                ("created_at", models.DateTimeField(auto_now_add=True)),
                ("expires_at", models.DateTimeField()),
                ("user", models.ForeignKey(on_delete=django.db.models.deletion.CASCADE, related_name="api_idempotency_keys", to=settings.AUTH_USER_MODEL)),
            ],
            options={"unique_together": {("user", "key", "path")}},
        ),
        migrations.AddIndex(model_name="idempotencykey", index=models.Index(fields=["user", "key"], name="api_idempot_user_id_38fd6a_idx")),
        migrations.AddIndex(model_name="idempotencykey", index=models.Index(fields=["expires_at"], name="api_idempot_expire_9c6f34_idx")),
    ]
