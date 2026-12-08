from django.db import transaction
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import SCIMToken, User, UserRole
from apps.organizations.models import Organization


SCIM_CONTENT_TYPE = "application/scim+json"


def scim_error(message, status=400):
    return Response(
        {
            "schemas": ["urn:ietf:params:scim:api:messages:2.0:Error"],
            "detail": message,
            "status": str(status),
        },
        status=status,
        content_type=SCIM_CONTENT_TYPE,
    )


def authenticate(request, organization_id):
    authorization = request.headers.get("Authorization", "")
    if not authorization.startswith("Bearer "):
        return None
    return SCIMToken.authenticate(authorization[7:].strip(), organization_id)


def serialize_user(user):
    profile = user.profile
    return {
        "schemas": ["urn:ietf:params:scim:schemas:core:2.0:User"],
        "id": str(user.pk),
        "userName": user.email,
        "active": bool(user.is_active and profile.is_active),
        "name": {"formatted": user.display_name, "givenName": user.first_name, "familyName": user.last_name},
        "displayName": user.display_name,
        "emails": [{"value": user.email, "primary": True}],
        "meta": {"resourceType": "User", "created": user.created_at.isoformat(), "lastModified": user.updated_at.isoformat()},
        "urn:docflow:params:scim:schemas:extension:enterprise:2.0:User": {"role": profile.role},
    }


class SCIMUserListView(APIView):
    authentication_classes = []
    permission_classes = []

    def get(self, request, organization_id):
        if not authenticate(request, organization_id):
            return scim_error("Invalid SCIM bearer token.", 401)
        organization = Organization.objects.filter(pk=organization_id, is_active=True).first()
        if not organization:
            return scim_error("Organization not found.", 404)
        users = User.objects.filter(profile__organization=organization).select_related("profile")
        resources = [serialize_user(user) for user in users.order_by("email")]
        return Response(
            {
                "schemas": ["urn:ietf:params:scim:api:messages:2.0:ListResponse"],
                "totalResults": len(resources),
                "startIndex": 1,
                "itemsPerPage": len(resources),
                "Resources": resources,
            },
            content_type=SCIM_CONTENT_TYPE,
        )

    @transaction.atomic
    def post(self, request, organization_id):
        if not authenticate(request, organization_id):
            return scim_error("Invalid SCIM bearer token.", 401)
        organization = Organization.objects.filter(pk=organization_id, is_active=True).first()
        if not organization:
            return scim_error("Organization not found.", 404)
        email = ((request.data.get("userName") or "") or ((request.data.get("emails") or [{}])[0].get("value", ""))).strip().lower()
        if not email:
            return scim_error("userName or emails[0].value is required.")
        if User.objects.filter(email=email).exists():
            return scim_error("A user with this email already exists.", 409)
        name = request.data.get("name") or {}
        full_name = name.get("formatted") or " ".join(filter(None, [name.get("givenName"), name.get("familyName")]))
        username_base = email.split("@", 1)[0][:120]
        username = username_base
        suffix = 1
        while User.objects.filter(username=username).exists():
            suffix += 1
            username = f"{username_base[:110]}-{suffix}"
        user = User.objects.create_user(username=username, email=email, full_name=full_name)
        role_extension = request.data.get("urn:docflow:params:scim:schemas:extension:enterprise:2.0:User", {})
        role = role_extension.get("role", UserRole.STAFF)
        allowed_roles = {value for value, _label in UserRole.choices if value != UserRole.SUPER_ADMIN}
        if role not in allowed_roles:
            role = UserRole.STAFF
        profile = user.profile
        profile.organization = organization
        profile.role = role
        profile.is_active = request.data.get("active", True)
        profile.save(update_fields=["organization", "role", "is_active", "updated_at"])
        user.is_active = profile.is_active
        user.save(update_fields=["is_active", "updated_at"])
        return Response(serialize_user(user), status=201, content_type=SCIM_CONTENT_TYPE)


class SCIMUserDetailView(APIView):
    authentication_classes = []
    permission_classes = []

    def get_user(self, request, organization_id, user_id):
        if not authenticate(request, organization_id):
            return None, scim_error("Invalid SCIM bearer token.", 401)
        user = User.objects.select_related("profile").filter(
            pk=user_id,
            profile__organization_id=organization_id,
        ).first()
        if not user:
            return None, scim_error("User not found.", 404)
        return user, None

    def get(self, request, organization_id, user_id):
        user, error = self.get_user(request, organization_id, user_id)
        if error:
            return error
        return Response(serialize_user(user), content_type=SCIM_CONTENT_TYPE)

    @transaction.atomic
    def patch(self, request, organization_id, user_id):
        user, error = self.get_user(request, organization_id, user_id)
        if error:
            return error
        operations = request.data.get("Operations", [])
        for operation in operations:
            if operation.get("op", "").lower() != "replace":
                continue
            path = (operation.get("path") or "").lower()
            value = operation.get("value")
            if path == "active":
                user.is_active = bool(value)
                user.profile.is_active = bool(value)
            elif path == "username" and value:
                user.email = str(value).lower()
            elif path == "name.formatted" and value:
                user.full_name = str(value)
        user.save(update_fields=["email", "full_name", "is_active", "updated_at"])
        user.profile.save(update_fields=["is_active", "updated_at"])
        return Response(serialize_user(user), content_type=SCIM_CONTENT_TYPE)

    def delete(self, request, organization_id, user_id):
        user, error = self.get_user(request, organization_id, user_id)
        if error:
            return error
        user.is_active = False
        user.profile.is_active = False
        user.save(update_fields=["is_active", "updated_at"])
        user.profile.save(update_fields=["is_active", "updated_at"])
        return Response(status=204)
