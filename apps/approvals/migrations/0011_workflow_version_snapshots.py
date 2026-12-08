from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("approvals", "0010_approvalworkflowstep_parallel_group_and_more"),
    ]

    operations = [
        migrations.AddField(
            model_name="approvalworkflow",
            name="version",
            field=models.PositiveIntegerField(default=1),
        ),
        migrations.AddField(
            model_name="approvalstep",
            name="workflow_version",
            field=models.PositiveIntegerField(default=0),
        ),
        migrations.AddField(
            model_name="documentrequest",
            name="workflow_version",
            field=models.PositiveIntegerField(default=0),
        ),
        migrations.AddField(
            model_name="documentrequest",
            name="workflow_snapshot",
            field=models.JSONField(blank=True, default=dict),
        ),
    ]
