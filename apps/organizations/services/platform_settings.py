from apps.organizations.models import OrganizationFeatureFlag, OrganizationPlatformSettings


def get_platform_settings(organization):
    settings, _ = OrganizationPlatformSettings.objects.get_or_create(organization=organization)
    return settings


def is_feature_enabled(organization, key, default=False):
    if not organization:
        return default
    flag = OrganizationFeatureFlag.objects.filter(
        organization=organization,
        key=key,
    ).first()
    return flag.enabled if flag else default
