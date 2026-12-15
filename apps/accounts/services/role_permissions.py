from apps.accounts.models import UserRole


ROLE_PERMISSIONS = {
    UserRole.SUPER_ADMIN: {"*"},
    UserRole.ORG_ADMIN: {
        "organizations.manage",
        "users.manage",
        "invitations.manage",
        "requests.read",
        "requests.write",
        "workflows.manage",
        "permissions.manage",
        "billing.manage",
        "sso.manage",
        "scim.manage",
        "integrations.manage",
        "reports.read",
        "audit.read",
    },
    UserRole.DEPARTMENT_HEAD: {
        "requests.read",
        "requests.write",
        "workflows.read",
        "reports.read",
    },
    UserRole.APPROVER: {
        "requests.read",
        "requests.approve",
        "workflows.read",
    },
    UserRole.AUDITOR: {
        "requests.read",
        "reports.read",
        "audit.read",
    },
    UserRole.STAFF: {
        "requests.read",
        "requests.write",
    },
}


def has_role_permission(user, permission, organization=None):
    if not user or not user.is_authenticated or not user.is_active:
        return False
    if user.is_superuser:
        return True

    profile = getattr(user, "profile", None)
    if not profile or not profile.is_active:
        return False
    if organization is not None and profile.organization_id != organization.pk:
        return False

    granted = ROLE_PERMISSIONS.get(profile.role, set())
    return "*" in granted or permission in granted
