from django.db import migrations, models


class Migration(migrations.Migration):

    dependencies = [
        ("approvals", "0009_requestwatcher"),
    ]

    operations = [
        migrations.AddField(
            model_name="approvalstep",
            name="parallel_group",
            field=models.PositiveIntegerField(default=0),
        ),
        migrations.AddField(
            model_name="approvalworkflowstep",
            name="parallel_group",
            field=models.PositiveIntegerField(
                default=0,
                help_text="Use the same positive group number to activate steps together. Zero is sequential.",
            ),
        ),
    ]
