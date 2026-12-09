from django.db import migrations


def backfill_memberships(apps, schema_editor):
    UserProfile = apps.get_model("accounts", "UserProfile")
    OrganizationMembership = apps.get_model("accounts", "OrganizationMembership")
    for profile in UserProfile.objects.filter(
        organization_id__isnull=False,
        is_active=True,
    ).iterator():
        OrganizationMembership.objects.get_or_create(
            user_id=profile.user_id,
            organization_id=profile.organization_id,
            defaults={
                "role": profile.role,
                "is_active": True,
                "is_default": True,
            },
        )


class Migration(migrations.Migration):
    dependencies = [
        ("accounts", "0010_serviceaccount_apikey_and_more"),
    ]

    operations = [
        migrations.RunPython(backfill_memberships, migrations.RunPython.noop),
    ]
