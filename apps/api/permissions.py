from rest_framework.permissions import BasePermission

from apps.accounts.models import OrganizationMembership, UserRole
from apps.accounts.services.access_control import granted_request_ids
from apps.accounts.services.policy_access import evaluate_access_policy
from apps.approvals.models import ApprovalWorkflow, DocumentRequest
from apps.departments.models import Department


def get_profile(user):
    return getattr(user, "profile", None)


def get_user_organization(user):
    if user.is_superuser:
        return None

    profile = get_profile(user)
    if not profile or not profile.is_active or not profile.organization_id:
        return None

    if not profile.organization.is_active:
        return None

    return profile.organization


def get_request_organization(request):
    """Resolve the active tenant without trusting an arbitrary client id."""

    user = request.user
    if user.is_superuser:
        return None

    profile = get_profile(user)
    if not profile or not profile.is_active:
        return None

    active_id = request.session.get("active_organization_id")
    if active_id:
        membership = OrganizationMembership.objects.select_related(
            "organization"
        ).filter(
            user=user,
            organization_id=active_id,
            is_active=True,
            organization__is_active=True,
        ).first()
        if membership:
            return membership.organization

    return get_user_organization(user)


def has_active_workspace(user):
    if not user.is_authenticated or not user.is_active:
        return False
    if user.is_superuser:
        return True
    return get_user_organization(user) is not None


class HasActiveWorkspace(BasePermission):
    message = "An active organization workspace is required."

    def has_permission(self, request, view):
        return has_active_workspace(request.user)


class HasAPIKeyScope(BasePermission):
    message = "This API key does not include the required scope."

    def has_permission(self, request, view):
        required = getattr(view, "required_api_scopes", {}).get(request.method)
        if not required or not hasattr(request.auth, "has_scope"):
            return True
        return request.auth.has_scope(required)


def scoped_requests(user, request=None):
    base = DocumentRequest.objects.select_related(
        "organization",
        "department",
        "created_by",
        "workflow",
    )
    if user.is_superuser:
        return base.all()

    organization = (
        get_request_organization(request)
        if request is not None
        else get_user_organization(user)
    )
    profile = get_profile(user)
    if not organization or not profile:
        return base.none()

    base = base.filter(organization=organization)
    if profile.role == UserRole.ORG_ADMIN or profile.role == UserRole.AUDITOR:
        return base
    if profile.role == UserRole.DEPARTMENT_HEAD:
        role_scope = base.filter(department_id=profile.department_id) if profile.department_id else base.none()
        return (base.filter(pk__in=granted_request_ids(user, organization)) | role_scope).distinct()
    if profile.role == UserRole.STAFF:
        return (base.filter(pk__in=granted_request_ids(user, organization)) | base.filter(created_by=user)).distinct()
    if profile.role == UserRole.APPROVER:
        return (base.filter(pk__in=granted_request_ids(user, organization)) | base.filter(approval_steps__assigned_to=user)).distinct()
    return base.none()


def scoped_workflows(user):
    organization = get_user_organization(user)
    if not organization:
        return ApprovalWorkflow.objects.none()
    return ApprovalWorkflow.objects.filter(
        organization=organization,
        is_active=True,
        lifecycle_status=ApprovalWorkflow.LifecycleStatus.PUBLISHED,
    ).prefetch_related("steps")


def scoped_departments(user):
    organization = get_user_organization(user)
    if not organization:
        return Department.objects.none()
    return Department.objects.filter(organization=organization, is_active=True)


def can_create_request(user):
    if user.is_superuser:
        return False
    profile = get_profile(user)
    return bool(
        profile
        and profile.is_active
        and profile.role in {
            UserRole.ORG_ADMIN,
            UserRole.DEPARTMENT_HEAD,
            UserRole.STAFF,
        }
        and get_user_organization(user)
    )


def can_manage_request(user, document_request):
    return bool(
        document_request.created_by_id == user.id
        and document_request.status == "DRAFT"
        and evaluate_access_policy(
            user=user,
            organization=document_request.organization,
            resource_type="REQUEST",
            action="write",
            context={
                "status": document_request.status,
                "category": document_request.category,
                "priority": document_request.priority,
            },
        )
    )
