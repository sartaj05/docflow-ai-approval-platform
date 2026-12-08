from django.conf import settings
from django.db import migrations, models
import django.db.models.deletion


class Migration(migrations.Migration):
    dependencies = [("approvals", "0012_conditional_workflow_steps")]

    operations = [
        migrations.AddField(
            model_name="approvalworkflowstep",
            name="fallback_approver",
            field=models.ForeignKey(
                blank=True,
                help_text="Optional approver assigned when the primary approver escalates or is unavailable.",
                null=True,
                on_delete=django.db.models.deletion.SET_NULL,
                related_name="workflow_steps_fallback",
                to=settings.AUTH_USER_MODEL,
            ),
        ),
    ]
