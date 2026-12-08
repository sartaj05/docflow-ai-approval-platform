from decimal import Decimal

from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import UserRole
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.approvals.models import ApprovalPolicy
from apps.approvals.services.policy_engine import simulate_policy_rules


def make_json_safe(value):
    if isinstance(value, Decimal):
        return str(value)
    if isinstance(value, dict):
        return {key: make_json_safe(item) for key, item in value.items()}
    if isinstance(value, list):
        return [make_json_safe(item) for item in value]
    return value


class PolicySimulationAPIView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request):
        profile = getattr(request.user, "profile", None)
        if not request.user.is_superuser and (
            not profile or profile.role != UserRole.ORG_ADMIN
        ):
            return Response(
                {"detail": "Only organization admins can simulate policies."},
                status=403,
            )

        organization = get_user_organization(request.user)
        policy = None
        policy_id = request.data.get("policy_id")
        if policy_id not in [None, ""]:
            try:
                policy = ApprovalPolicy.objects.select_related(
                    "assign_workflow",
                    "fixed_approver",
                ).get(pk=int(policy_id))
            except (TypeError, ValueError, ApprovalPolicy.DoesNotExist):
                return Response({"detail": "A valid policy_id is required."}, status=400)

            if organization is not None and policy.organization_id != organization.id:
                return Response({"detail": "Policy is outside your organization."}, status=404)

        try:
            result = simulate_policy_rules(
                organization,
                amount=request.data.get("amount"),
                category=request.data.get("category", ""),
                priority=request.data.get("priority", ""),
                risk_level=request.data.get("risk_level", ""),
                policy=policy,
            )
        except ValueError as error:
            return Response({"detail": str(error)}, status=400)

        return Response(make_json_safe(result))
