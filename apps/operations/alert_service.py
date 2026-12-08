from django.utils import timezone

from apps.accounts.models import UserRole
from apps.approvals.models import ApprovalStep, ApprovalStepStatus
from apps.documents.models import AIReviewStatus, DocumentAttachment, ProcessingStatus
from apps.notifications.models import NotificationType
from apps.notifications.services.notification_service import create_notification
from apps.operations.models import OperationalAlertEvent, OperationalAlertRule, OperationalMetric


def metric_value(rule):
    organization = rule.organization
    if rule.metric == OperationalMetric.FAILED_DOCUMENTS:
        return DocumentAttachment.objects.filter(
            request__organization=organization,
            processing_status=ProcessingStatus.FAILED,
        ).count()
    if rule.metric == OperationalMetric.OVERDUE_APPROVALS:
        return ApprovalStep.objects.filter(
            request__organization=organization,
            status=ApprovalStepStatus.PENDING,
            is_overdue=True,
        ).count()
    if rule.metric == OperationalMetric.AI_REVIEW_BACKLOG:
        return DocumentAttachment.objects.filter(
            request__organization=organization,
            ai_review_status=AIReviewStatus.PENDING,
        ).count()
    return 0


def evaluate_alert_rules():
    now = timezone.now()
    summary = {"checked": 0, "triggered": 0}
    rules = OperationalAlertRule.objects.select_related("organization").filter(is_active=True)
    for rule in rules:
        summary["checked"] += 1
        value = metric_value(rule)
        if value < rule.threshold:
            continue
        recent = rule.events.filter(
            triggered_at__gte=now - timezone.timedelta(minutes=rule.cooldown_minutes),
        ).exists()
        if recent:
            continue
        message = f"{rule.name}: {rule.metric} measured {value}, threshold is {rule.threshold}."
        event = OperationalAlertEvent.objects.create(rule=rule, measured_value=value, message=message)
        recipients = rule.organization.user_profiles.filter(
            role__in=[UserRole.ORG_ADMIN, UserRole.AUDITOR],
            is_active=True,
            user__is_active=True,
        ).select_related("user")
        for profile in recipients:
            create_notification(
                recipient=profile.user,
                organization=rule.organization,
                notification_type=NotificationType.INFO,
                title=f"Operational alert: {rule.name}",
                message=message,
                object_type="OperationalAlertEvent",
                object_id=event.pk,
            )
        summary["triggered"] += 1
    return summary
