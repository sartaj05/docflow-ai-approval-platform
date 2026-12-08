from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import UserRole
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.operations.models import OperationalAlertEvent, OperationalAlertRule, OperationalMetric


def can_manage_operations(user):
    return user.is_superuser or getattr(getattr(user, "profile", None), "role", None) == UserRole.ORG_ADMIN


class OperationalAlertRuleView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        rules = OperationalAlertRule.objects.filter(organization=organization)
        return Response([
            {
                "id": rule.pk,
                "name": rule.name,
                "metric": rule.metric,
                "threshold": rule.threshold,
                "cooldown_minutes": rule.cooldown_minutes,
                "is_active": rule.is_active,
            }
            for rule in rules
        ])

    def post(self, request):
        if not can_manage_operations(request.user):
            return Response({"detail": "Only organization admins can manage alert rules."}, status=403)
        organization = get_user_organization(request.user)
        metric = request.data.get("metric")
        if metric not in {value for value, _label in OperationalMetric.choices}:
            return Response({"detail": "Invalid operational metric."}, status=400)
        try:
            threshold = max(1, int(request.data.get("threshold", 1)))
            cooldown_minutes = max(1, int(request.data.get("cooldown_minutes", 60)))
        except (TypeError, ValueError):
            return Response({"detail": "threshold and cooldown_minutes must be integers."}, status=400)
        rule = OperationalAlertRule.objects.create(
            organization=organization,
            name=request.data.get("name", "Operational alert"),
            metric=metric,
            threshold=threshold,
            cooldown_minutes=cooldown_minutes,
            is_active=request.data.get("is_active", True),
            created_by=request.user,
        )
        return Response({"id": rule.pk, "name": rule.name, "metric": rule.metric}, status=201)


class OperationalAlertEventView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        events = OperationalAlertEvent.objects.select_related("rule").filter(rule__organization=organization)[:100]
        return Response([
            {
                "id": event.pk,
                "rule": event.rule.name,
                "measured_value": event.measured_value,
                "message": event.message,
                "triggered_at": event.triggered_at,
                "acknowledged_at": event.acknowledged_at,
            }
            for event in events
        ])
