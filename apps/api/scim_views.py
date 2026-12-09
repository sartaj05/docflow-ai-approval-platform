from django.db import transaction
from rest_framework.response import Response
from rest_framework.parsers import JSONParser
from rest_framework.views import APIView

from apps.accounts.models import SCIMGroup, SCIMToken, User, UserRole
from apps.organizations.models import Organization


SCIM_CONTENT_TYPE = "application/scim+json"


class SCIMJSONParser(JSONParser):
    media_type = SCIM_CONTENT_TYPE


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
        "externalId": str(user.pk),
        "userName": user.email,
        "active": bool(user.is_active and profile.is_active),
        "name": {"formatted": user.display_name, "givenName": user.first_name, "familyName": user.last_name},
        "displayName": user.display_name,
        "emails": [{"value": user.email, "primary": True}],
        "meta": {"resourceType": "User", "created": user.created_at.isoformat(), "lastModified": user.updated_at.isoformat()},
        "urn:docflow:params:scim:schemas:extension:enterprise:2.0:User": {"role": profile.role},
    }


def serialize_group(group):
    return {
        "schemas": ["urn:ietf:params:scim:schemas:core:2.0:Group"],
        "id": str(group.pk),
        "externalId": group.external_id or str(group.pk),
        "displayName": group.display_name,
        "members": [
            {"value": str(user.pk), "display": user.display_name}
            for user in group.members.filter(
                profile__organization_id=group.organization_id,
                is_active=True,
            ).select_related("profile")
        ],
        "meta": {
            "resourceType": "Group",
            "created": group.created_at.isoformat(),
            "lastModified": group.updated_at.isoformat(),
        },
    }


def organization_for_scim(request, organization_id):
    if not authenticate(request, organization_id):
        return None, scim_error("Invalid SCIM bearer token.", 401)
    organization = Organization.objects.filter(pk=organization_id, is_active=True).first()
    if not organization:
        return None, scim_error("Organization not found.", 404)
    return organization, None


def _page_response(resources, start_index):
    return {
        "schemas": ["urn:ietf:params:scim:api:messages:2.0:ListResponse"],
        "totalResults": len(resources),
        "startIndex": start_index,
        "itemsPerPage": len(resources),
        "Resources": resources,
    }


def _member_users(organization, members):
    values = members or []
    ids = [item.get("value") for item in values if isinstance(item, dict)]
    return User.objects.filter(
        pk__in=[value for value in ids if str(value).isdigit()],
        profile__organization=organization,
        is_active=True,
        profile__is_active=True,
    )


class SCIMUserListView(APIView):
    authentication_classes = []
    permission_classes = []
    parser_classes = [SCIMJSONParser, JSONParser]

    def get(self, request, organization_id):
        organization, error = organization_for_scim(request, organization_id)
        if error:
            return error
        users = User.objects.filter(profile__organization=organization).select_related("profile")
        filter_value = request.query_params.get("filter", "")
        if filter_value.lower().startswith("username eq "):
            email = filter_value.split(" ", 2)[2].strip('"\'')
            users = users.filter(email__iexact=email)
        start_index = max(int(request.query_params.get("startIndex", 1)), 1)
        count = max(int(request.query_params.get("count", 100)), 1)
        ordered = users.order_by("email")
        total = ordered.count()
        resources = [
            serialize_user(user)
            for user in ordered[start_index - 1 : start_index - 1 + count]
        ]
        payload = _page_response(resources, start_index)
        payload["totalResults"] = total
        return Response(payload, content_type=SCIM_CONTENT_TYPE)

    @transaction.atomic
    def post(self, request, organization_id):
        organization, error = organization_for_scim(request, organization_id)
        if error:
            return error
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
    parser_classes = [SCIMJSONParser, JSONParser]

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


class SCIMGroupListView(APIView):
    authentication_classes = []
    permission_classes = []
    parser_classes = [SCIMJSONParser, JSONParser]

    def get(self, request, organization_id):
        organization, error = organization_for_scim(request, organization_id)
        if error:
            return error
        groups = SCIMGroup.objects.filter(organization=organization, is_active=True)
        filter_value = request.query_params.get("filter", "")
        if filter_value.lower().startswith("displayname eq "):
            name = filter_value.split(" ", 2)[2].strip('"\'')
            groups = groups.filter(display_name__iexact=name)
        start_index = max(int(request.query_params.get("startIndex", 1)), 1)
        count = max(int(request.query_params.get("count", 100)), 1)
        ordered = groups.order_by("display_name")
        total = ordered.count()
        resources = [
            serialize_group(group)
            for group in ordered[start_index - 1 : start_index - 1 + count]
        ]
        payload = _page_response(resources, start_index)
        payload["totalResults"] = total
        return Response(payload, content_type=SCIM_CONTENT_TYPE)

    @transaction.atomic
    def post(self, request, organization_id):
        organization, error = organization_for_scim(request, organization_id)
        if error:
            return error
        display_name = str(request.data.get("displayName", "")).strip()
        if not display_name:
            return scim_error("displayName is required.")
        if SCIMGroup.objects.filter(
            organization=organization,
            display_name__iexact=display_name,
        ).exists():
            return scim_error("A group with this displayName already exists.", 409)
        group = SCIMGroup.objects.create(
            organization=organization,
            external_id=str(request.data.get("externalId", "")).strip(),
            display_name=display_name,
        )
        group.members.set(_member_users(organization, request.data.get("members")))
        return Response(
            serialize_group(group),
            status=201,
            content_type=SCIM_CONTENT_TYPE,
        )


class SCIMGroupDetailView(APIView):
    authentication_classes = []
    permission_classes = []
    parser_classes = [SCIMJSONParser, JSONParser]

    def get_group(self, request, organization_id, group_id):
        organization, error = organization_for_scim(request, organization_id)
        if error:
            return None, error
        group = SCIMGroup.objects.filter(
            pk=group_id,
            organization=organization,
        ).first()
        if not group:
            return None, scim_error("Group not found.", 404)
        return group, None

    def get(self, request, organization_id, group_id):
        group, error = self.get_group(request, organization_id, group_id)
        if error:
            return error
        return Response(serialize_group(group), content_type=SCIM_CONTENT_TYPE)

    @transaction.atomic
    def put(self, request, organization_id, group_id):
        return self._update(request, organization_id, group_id, replace=True)

    @transaction.atomic
    def patch(self, request, organization_id, group_id):
        return self._update(request, organization_id, group_id, replace=False)

    def _update(self, request, organization_id, group_id, replace):
        group, error = self.get_group(request, organization_id, group_id)
        if error:
            return error
        organization = group.organization
        if replace:
            display_name = str(request.data.get("displayName", "")).strip()
            if not display_name:
                return scim_error("displayName is required.")
            group.display_name = display_name
            group.external_id = str(request.data.get("externalId", "")).strip()
            group.is_active = request.data.get("active", True) is not False
            group.members.set(_member_users(organization, request.data.get("members")))
        else:
            operations = request.data.get("Operations", [])
            if not operations:
                operations = [{"op": "replace", "value": request.data}]
            for operation in operations:
                op = str(operation.get("op", "replace")).lower()
                path = str(operation.get("path", "")).lower()
                value = operation.get("value")
                if path in {"displayname", "display_name"}:
                    group.display_name = str(value).strip()
                elif path == "active":
                    group.is_active = value is not False
                elif path in {"members", ""}:
                    users = _member_users(
                        organization,
                        value if isinstance(value, list) else [value],
                    )
                    if op == "remove":
                        group.members.remove(*users)
                    else:
                        group.members.add(*users)
        group.save(update_fields=["display_name", "external_id", "is_active", "updated_at"])
        return Response(serialize_group(group), content_type=SCIM_CONTENT_TYPE)

    def delete(self, request, organization_id, group_id):
        group, error = self.get_group(request, organization_id, group_id)
        if error:
            return error
        group.is_active = False
        group.save(update_fields=["is_active", "updated_at"])
        return Response(status=204)
