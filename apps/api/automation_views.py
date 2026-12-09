from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.integrations.models import AutomationExecution, AutomationRule


def _is_admin(user):
    return user.is_superuser or getattr(getattr(user, "profile", None), "role", "") == "ORG_ADMIN"


def _rule_data(rule):
    return {
        "id": rule.pk,
        "name": rule.name,
        "event_type": rule.event_type,
        "conditions": rule.conditions,
        "actions": rule.actions,
        "is_active": rule.is_active,
        "created_at": rule.created_at,
    }


class AutomationRuleView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not _is_admin(request.user):
            return Response({"detail": "Only organization admins can manage automation rules."}, status=403)
        rules = AutomationRule.objects.filter(organization=get_user_organization(request.user))
        return Response([_rule_data(rule) for rule in rules])

    def post(self, request):
        if not _is_admin(request.user):
            return Response({"detail": "Only organization admins can manage automation rules."}, status=403)
        name = str(request.data.get("name", "")).strip()
        event_type = str(request.data.get("event_type", "")).strip()
        actions = request.data.get("actions", [])
        if not name or not event_type or not isinstance(actions, list):
            return Response({"detail": "name, event_type, and an actions list are required."}, status=400)
        rule = AutomationRule.objects.create(
            organization=get_user_organization(request.user),
            name=name,
            event_type=event_type,
            conditions=request.data.get("conditions", {}),
            actions=actions,
            is_active=bool(request.data.get("is_active", True)),
            created_by=request.user,
        )
        return Response(_rule_data(rule), status=201)


class AutomationExecutionView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not _is_admin(request.user):
            return Response({"detail": "Only organization admins can view automation executions."}, status=403)
        executions = AutomationExecution.objects.filter(
            rule__organization=get_user_organization(request.user)
        )[:100]
        return Response([
            {
                "id": item.pk,
                "rule_id": item.rule_id,
                "event_key": item.event_key,
                "status": item.status,
                "result": item.result,
                "error_message": item.error_message,
                "executed_at": item.executed_at,
            }
            for item in executions
        ])
