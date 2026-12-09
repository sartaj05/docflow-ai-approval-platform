from django.db.models import Q
from django.utils import timezone

from apps.accounts.models import DelegatedAdminGrant, ResourceAccessGrant, UserRole


def is_delegated_admin(user, organization, scope="*"):
    if not user or not user.is_authenticated or not organization:
        return False
    if user.is_superuser:
        return True
    profile = getattr(user, "profile", None)
    if profile and profile.organization_id == organization.id and profile.role == UserRole.ORG_ADMIN:
        return True
    grants = DelegatedAdminGrant.objects.filter(
        organization=organization, delegate=user, is_active=True,
    ).filter(Q(expires_at__isnull=True) | Q(expires_at__gt=timezone.now()))
    return any(scope in (grant.scopes or []) or "*" in (grant.scopes or []) for grant in grants)


def has_resource_permission(user, *, organization, resource_type, resource_id, permission):
    if not user or not user.is_authenticated or not organization:
        return False
    if is_delegated_admin(user, organization, "resources.read"):
        return True
    grants = ResourceAccessGrant.objects.filter(
        organization=organization, user=user, resource_type=resource_type,
        resource_id=resource_id, is_active=True,
    ).filter(Q(expires_at__isnull=True) | Q(expires_at__gt=timezone.now()))
    return any(permission in (grant.permissions or []) or "*" in (grant.permissions or []) for grant in grants)


def granted_request_ids(user, organization):
    if not user or not organization:
        return []
    return ResourceAccessGrant.objects.filter(
        organization=organization, user=user,
        resource_type=ResourceAccessGrant.ResourceType.REQUEST,
        is_active=True,
    ).filter(Q(expires_at__isnull=True) | Q(expires_at__gt=timezone.now())).values_list(
        "resource_id", flat=True
    )
