from django.db import transaction

from apps.approvals.services.condition_engine import evaluate_condition_rules
from apps.integrations.models import AutomationExecution, AutomationRule
from apps.notifications.models import NotificationType
from apps.notifications.services.notification_service import create_notification


def _apply_actions(rule, document_request, actions):
    results = []
    for action in actions or []:
        action_type = str(action.get("type", "")).upper()
        if action_type == "NOTIFY_CREATOR":
            if not document_request.created_by:
                results.append({"type": action_type, "skipped": True})
                continue
            notification = create_notification(
                recipient=document_request.created_by,
                organization=document_request.organization,
                notification_type=NotificationType.INFO,
                title=str(action.get("title") or f"Automation: {rule.name}"),
                message=str(action.get("message") or f"Automation rule '{rule.name}' matched."),
                object_type="DocumentRequest",
                object_id=document_request.pk,
            )
            results.append({"type": action_type, "notification_id": notification.pk})
        elif action_type == "SET_PRIORITY":
            priority = str(action.get("priority", "")).upper()
            if priority not in {"LOW", "MEDIUM", "HIGH", "URGENT"}:
                raise ValueError("SET_PRIORITY requires a valid priority.")
            document_request.priority = priority
            document_request.save(update_fields=["priority", "updated_at"])
            results.append({"type": action_type, "priority": priority})
        else:
            raise ValueError(f"Unsupported automation action: {action_type}")
    return results


@transaction.atomic
def emit_automation_event(*, document_request, event_type, event_key, payload=None):
    summary = {"matched": 0, "executed": 0, "skipped": 0, "failed": 0}
    rules = AutomationRule.objects.filter(
        organization_id=document_request.organization_id,
        event_type=event_type,
        is_active=True,
    )
    for rule in rules:
        if not evaluate_condition_rules(document_request, rule.conditions):
            continue
        summary["matched"] += 1
        execution, created = AutomationExecution.objects.get_or_create(
            rule=rule,
            event_key=event_key,
            defaults={"event_payload": payload or {}, "status": AutomationExecution.Status.SUCCEEDED},
        )
        if not created:
            summary["skipped"] += 1
            continue
        try:
            result = _apply_actions(rule, document_request, rule.actions)
            execution.status = AutomationExecution.Status.SUCCEEDED
            execution.result = {"actions": result}
            execution.save(update_fields=["status", "result"])
            summary["executed"] += 1
        except Exception as exc:
            execution.status = AutomationExecution.Status.FAILED
            execution.error_message = str(exc)
            execution.save(update_fields=["status", "error_message"])
            summary["failed"] += 1
    return summary
