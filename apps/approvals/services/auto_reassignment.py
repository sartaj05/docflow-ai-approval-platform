from django.db import transaction
from django.utils import timezone

from apps.accounts.models import User, UserRole
from apps.approvals.models import ApprovalReassignment, ApprovalStep, ApprovalStepStatus
from apps.approvals.services.business_calendar import add_business_hours
from apps.audit.models import AuditAction
from apps.audit.services.audit_logger import create_audit_log
from apps.notifications.services.notification_service import notify_approval_assigned


def _candidate_users(step):
    organization = step.request.organization
    workflow_step = step.workflow_step
    candidates = []

    if workflow_step and workflow_step.fallback_approver_id:
        candidates.append(workflow_step.fallback_approver)
    if workflow_step:
        candidates.extend(
            assignment.approver
            for assignment in workflow_step.backup_assignments.select_related("approver")
        )
    if step.request.department and step.request.department.head:
        candidates.append(step.request.department.head)
    candidates.extend(
        User.objects.filter(
            profile__organization=organization,
            profile__role=UserRole.ORG_ADMIN,
            profile__is_active=True,
            is_active=True,
        ).order_by("id")
    )

    previous_ids = set(step.reassignments.values_list("to_user_id", flat=True))
    for candidate in candidates:
        if (
            candidate
            and candidate.is_active
            and getattr(candidate, "profile", None)
            and candidate.profile.is_active
            and candidate.profile.organization_id == organization.id
            and candidate.id != step.assigned_to_id
            and candidate.id not in previous_ids
        ):
            return candidate

    return None


@transaction.atomic
def reassign_overdue_steps(now=None):
    now = now or timezone.now()
    summary = {"checked": 0, "reassigned": 0, "skipped": 0}
    steps = ApprovalStep.objects.select_related(
        "request",
        "request__organization",
        "request__department",
        "request__department__head",
        "assigned_to",
        "workflow_step",
    ).filter(
        status=ApprovalStepStatus.PENDING,
        is_current=True,
        due_at__lt=now,
    ).order_by("due_at")

    for step in steps:
        summary["checked"] += 1
        if step.last_reassigned_at and (now - step.last_reassigned_at).total_seconds() < 3600:
            summary["skipped"] += 1
            continue
        candidate = _candidate_users(step)
        if not candidate:
            summary["skipped"] += 1
            continue

        previous = step.assigned_to
        step.assigned_to = candidate
        step.reassignment_count += 1
        step.last_reassigned_at = now
        step.is_overdue = False
        sla_hours = step.workflow_step.sla_hours if step.workflow_step else 24
        calendar = (
            step.workflow_step.workflow.business_calendar
            if step.workflow_step_id
            else None
        )
        step.due_at = add_business_hours(now, sla_hours, calendar)
        step.save(update_fields=[
            "assigned_to",
            "reassignment_count",
            "last_reassigned_at",
            "is_overdue",
            "due_at",
            "updated_at",
        ])
        ApprovalReassignment.objects.create(
            step=step,
            from_user=previous,
            to_user=candidate,
            reason="Automatic overdue approval reassignment",
        )
        notify_approval_assigned(approval_step=step)
        create_audit_log(
            request=None,
            organization=step.request.organization,
            action=AuditAction.UPDATED,
            model_name="ApprovalStep",
            object_id=step.pk,
            message=f"Approval step reassigned to {candidate.display_name}.",
            extra_data={
                "request_id": step.request_id,
                "from_user_id": previous.id if previous else None,
                "to_user_id": candidate.id,
                "reassignment_count": step.reassignment_count,
            },
        )
        summary["reassigned"] += 1

    return summary
