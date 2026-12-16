import secrets

from django.contrib.auth.password_validation import validate_password
from django.core.exceptions import ValidationError
from django.db import transaction
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import User, UserRole
from apps.api.identity_views import is_org_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.departments.models import Department
from apps.audit.models import AuditAction
from apps.audit.services.audit_logger import create_audit_log


MANAGED_ROLES = {
    value for value, _label in UserRole.choices if value != UserRole.SUPER_ADMIN
}


def _serialize_user(user):
    profile = getattr(user, "profile", None)
    return {
        "id": user.pk,
        "username": user.get_username(),
        "email": user.email,
        "name": user.display_name,
        "full_name": user.full_name,
        "role": profile.role if profile else UserRole.STAFF,
        "department_id": profile.department_id if profile else None,
        "department": profile.department.name if profile and profile.department_id else None,
        "is_active": bool(user.is_active and profile and profile.is_active),
        "created_at": user.created_at,
        "last_login": user.last_login,
    }


def _organization_for_request(request):
    if request.user.is_superuser:
        organization_id = request.data.get("organization_id") or request.query_params.get(
            "organization_id"
        )
        from apps.organizations.models import Organization

        return Organization.objects.filter(pk=organization_id, is_active=True).first()
    return get_user_organization(request.user)


def _department_for_payload(organization, department_id):
    if not department_id:
        return None
    return Department.objects.filter(
        pk=department_id,
        organization=organization,
        is_active=True,
    ).first()


class UserAdminListView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def _authorize(self, request):
        if not is_org_admin(request.user):
            return None, Response(
                {"detail": "Only organization admins can manage users."},
                status=403,
            )
        organization = _organization_for_request(request)
        if not organization:
            return None, Response(
                {"detail": "An active organization is required."},
                status=400,
            )
        return organization, None

    def get(self, request):
        organization, error = self._authorize(request)
        if error:
            return error
        users = User.objects.filter(profile__organization=organization).select_related(
            "profile",
            "profile__department",
        )
        status = request.query_params.get("status", "all")
        if status == "active":
            users = users.filter(is_active=True, profile__is_active=True)
        elif status == "inactive":
            users = users.filter(is_active=False) | users.filter(profile__is_active=False)
        return Response([_serialize_user(user) for user in users.order_by("full_name", "username")])

    def post(self, request):
        organization, error = self._authorize(request)
        if error:
            return error

        username = str(request.data.get("username", "")).strip()
        email = str(request.data.get("email", "")).strip().lower()
        full_name = str(request.data.get("full_name", "")).strip()
        role = str(request.data.get("role", UserRole.STAFF)).strip().upper()
        password = str(request.data.get("password", ""))
        if not username or not email:
            return Response({"detail": "username and email are required."}, status=400)
        if role not in MANAGED_ROLES:
            return Response({"detail": "The requested role is not allowed."}, status=400)
        if User.objects.filter(username__iexact=username).exists():
            return Response({"detail": "That username is already in use."}, status=400)
        if User.objects.filter(email__iexact=email).exists():
            return Response({"detail": "That email is already in use."}, status=400)

        department = _department_for_payload(organization, request.data.get("department_id"))
        if request.data.get("department_id") and department is None:
            return Response({"detail": "Department is outside the organization."}, status=400)

        temporary_password = None
        if not password:
            temporary_password = secrets.token_urlsafe(16)
            password = temporary_password
        try:
            validate_password(password)
        except ValidationError as validation_error:
            return Response({"detail": validation_error.messages}, status=400)

        with transaction.atomic():
            user = User.objects.create_user(
                username=username,
                email=email,
                password=password,
                full_name=full_name,
                is_active=True,
            )
            profile = user.profile
            profile.organization = organization
            profile.department = department
            profile.role = role
            profile.is_active = True
            profile.save(update_fields=["organization", "department", "role", "is_active", "updated_at"])

        payload = _serialize_user(user)
        create_audit_log(
            request=request,
            organization=organization,
            action=AuditAction.CREATED,
            model_name="User",
            object_id=user.pk,
            message=f"User {user.email} was created for workspace administration.",
            extra_data={"role": role, "department_id": department.pk if department else None},
        )
        if temporary_password:
            payload["temporary_password"] = temporary_password
        return Response(payload, status=201)


class UserAdminDetailView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def _get_user(self, request, pk):
        if not is_org_admin(request.user):
            return None, Response(
                {"detail": "Only organization admins can manage users."},
                status=403,
            )
        organization = _organization_for_request(request)
        user = User.objects.filter(
            pk=pk,
            profile__organization=organization,
        ).select_related("profile", "profile__department").first()
        if not user:
            return None, Response({"detail": "User not found."}, status=404)
        return user, None

    def patch(self, request, pk):
        user, error = self._get_user(request, pk)
        if error:
            return error
        if user.pk == request.user.pk and request.data.get("is_active") is False:
            return Response({"detail": "You cannot deactivate your own account."}, status=400)

        profile = user.profile
        if "email" in request.data:
            email = str(request.data["email"]).strip().lower()
            if not email:
                return Response({"detail": "Email cannot be empty."}, status=400)
            if User.objects.filter(email__iexact=email).exclude(pk=user.pk).exists():
                return Response({"detail": "That email is already in use."}, status=400)
            user.email = email
        if "full_name" in request.data:
            user.full_name = str(request.data["full_name"]).strip()
        if "role" in request.data:
            role = str(request.data["role"]).strip().upper()
            if role not in MANAGED_ROLES:
                return Response({"detail": "The requested role is not allowed."}, status=400)
            profile.role = role
        if "department_id" in request.data:
            organization = profile.organization
            department = _department_for_payload(organization, request.data.get("department_id"))
            if request.data.get("department_id") and department is None:
                return Response({"detail": "Department is outside the organization."}, status=400)
            profile.department = department
        if "is_active" in request.data:
            active = bool(request.data["is_active"])
            user.is_active = active
            profile.is_active = active

        with transaction.atomic():
            user.save(update_fields=["email", "full_name", "is_active", "updated_at"])
            profile.save(update_fields=["role", "department", "is_active", "updated_at"])
        create_audit_log(
            request=request,
            organization=profile.organization,
            action=AuditAction.UPDATED,
            model_name="User",
            object_id=user.pk,
            message=f"User {user.email} was updated by workspace administration.",
            extra_data={
                "role": profile.role,
                "department_id": profile.department_id,
                "is_active": user.is_active,
            },
        )
        return Response(_serialize_user(user))

    def delete(self, request, pk):
        user, error = self._get_user(request, pk)
        if error:
            return error
        if user.pk == request.user.pk:
            return Response({"detail": "You cannot deactivate your own account."}, status=400)
        user.is_active = False
        user.profile.is_active = False
        user.save(update_fields=["is_active", "updated_at"])
        user.profile.save(update_fields=["is_active", "updated_at"])
        create_audit_log(
            request=request,
            organization=user.profile.organization,
            action=AuditAction.DELETED,
            model_name="User",
            object_id=user.pk,
            message=f"User {user.email} was deactivated.",
        )
        return Response(_serialize_user(user))


class UserAdminPasswordResetView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, pk):
        if not is_org_admin(request.user):
            return Response(
                {"detail": "Only organization admins can manage users."},
                status=403,
            )
        organization = _organization_for_request(request)
        user = User.objects.filter(pk=pk, profile__organization=organization).first()
        if not user:
            return Response({"detail": "User not found."}, status=404)
        password = str(request.data.get("password", "")) or secrets.token_urlsafe(16)
        try:
            validate_password(password, user=user)
        except ValidationError as validation_error:
            return Response({"detail": validation_error.messages}, status=400)
        user.set_password(password)
        user.save(update_fields=["password", "updated_at"])
        create_audit_log(
            request=request,
            organization=user.profile.organization,
            action=AuditAction.UPDATED,
            model_name="User",
            object_id=user.pk,
            message=f"Password reset issued for {user.email}.",
            extra_data={"password_reset": True},
        )
        return Response({"temporary_password": password})
