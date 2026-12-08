from django.db import migrations, models


class Migration(migrations.Migration):
    dependencies = [("approvals", "0011_workflow_version_snapshots")]

    operations = [
        migrations.AddField(
            model_name="approvalworkflowstep",
            name="condition_rules",
            field=models.JSONField(
                blank=True,
                default=dict,
                help_text=(
                    "Optional JSON rule tree. Example: "
                    '{"all": [{"field": "amount", "operator": "gte", "value": 10000}]}'
                ),
            ),
        ),
    ]
