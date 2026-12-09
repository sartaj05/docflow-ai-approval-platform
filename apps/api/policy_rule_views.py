from django.utils.dateparse import parse_datetime
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import AccessPolicy
from apps.accounts.services.access_control import is_delegated_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization


def _policy_data(policy):
    return {
        "id": policy.pk,
        "name": policy.name,
        "resource_type": policy.resource_type,
        "action": policy.action,
        "effect": policy.effect,
        "role": policy.role,
        "conditions": policy.conditions,
        "starts_at": policy.starts_at,
        "expires_at": policy.expires_at,
        "is_active": policy.is_active,
    }


class AccessPolicyView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        if not organization:
            return Response({"detail": "An active organization is required."}, status=400)
        policies = AccessPolicy.objects.filter(organization=organization)
        return Response([_policy_data(policy) for policy in policies])

    def post(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_delegated_admin(request.user, organization, "policies.manage"):
            return Response({"detail": "Access policy administration is not allowed."}, status=403)
        try:
            resource_type = str(request.data.get("resource_type", "")).upper()
            if resource_type not in AccessPolicy.ResourceType.values:
                raise ValueError("Unsupported resource_type.")
            conditions = request.data.get("conditions", {})
            if not isinstance(conditions, dict):
                raise ValueError("conditions must be a JSON object.")
            starts_at = parse_datetime(str(request.data["starts_at"])) if request.data.get("starts_at") else None
            expires_at = parse_datetime(str(request.data["expires_at"])) if request.data.get("expires_at") else None
            if expires_at and starts_at and expires_at <= starts_at:
                raise ValueError("expires_at must be after starts_at.")
        except (TypeError, ValueError) as exc:
            return Response({"detail": str(exc)}, status=400)
        name = str(request.data.get("name", "")).strip()
        if not name:
            return Response({"detail": "name is required."}, status=400)
        policy = AccessPolicy.objects.create(
            organization=organization,
            name=name,
            resource_type=resource_type,
            action=str(request.data.get("action", "read")).strip().lower(),
            effect=str(request.data.get("effect", AccessPolicy.Effect.ALLOW)).upper(),
            role=str(request.data.get("role", "")).upper(),
            conditions=conditions,
            starts_at=starts_at,
            expires_at=expires_at,
            created_by=request.user,
        )
        return Response(_policy_data(policy), status=201)
