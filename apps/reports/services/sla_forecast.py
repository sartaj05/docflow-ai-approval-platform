from collections import defaultdict
from datetime import timedelta

from django.utils import timezone

from apps.approvals.models import ApprovalStep, ApprovalStepStatus


def build_sla_forecast(queryset, horizon_days=30):
    now = timezone.now()
    horizon = now + timedelta(days=horizon_days)
    steps = list(
        ApprovalStep.objects.filter(
            request__in=queryset,
            status=ApprovalStepStatus.PENDING,
            is_current=True,
        ).select_related("assigned_to", "assigned_to__profile", "request__department")
    )
    overdue = 0
    due_in_horizon = 0
    predicted_breaches = 0
    buckets = defaultdict(list)
    for step in steps:
        due_at = step.due_at
        is_overdue = bool(step.is_overdue or (due_at and due_at <= now))
        if is_overdue:
            overdue += 1
        if due_at and due_at <= horizon:
            due_in_horizon += 1
            if is_overdue or step.escalation_count or step.reminder_sent_at:
                predicted_breaches += 1
        role = getattr(getattr(step.assigned_to, "profile", None), "role", None) or step.role_required
        department = step.request.department.name if step.request.department_id else "No Department"
        key = f"{department}:{role}"
        age_hours = max((now - step.created_at).total_seconds() / 3600, 0)
        buckets[key].append({"step": step, "age_hours": age_hours, "is_overdue": is_overdue})
    bottlenecks = []
    for key, entries in buckets.items():
        bottlenecks.append({
            "key": key,
            "department": key.rsplit(":", 1)[0],
            "role": key.rsplit(":", 1)[1],
            "pending_steps": len(entries),
            "overdue_steps": sum(1 for item in entries if item["is_overdue"]),
            "average_age_hours": round(sum(item["age_hours"] for item in entries) / len(entries), 2),
            "oldest_due_at": min((item["step"].due_at for item in entries if item["step"].due_at), default=None),
        })
    bottlenecks.sort(key=lambda item: (-item["overdue_steps"], -item["pending_steps"], -item["average_age_hours"]))
    breach_probability = round((predicted_breaches / due_in_horizon) * 100, 2) if due_in_horizon else 0
    return {
        "horizon_days": horizon_days,
        "generated_at": now,
        "current": {"pending_steps": len(steps), "overdue_steps": overdue},
        "forecast": {
            "due_in_horizon": due_in_horizon,
            "predicted_breaches": predicted_breaches,
            "breach_probability": breach_probability,
        },
        "bottlenecks": bottlenecks[:10],
    }
