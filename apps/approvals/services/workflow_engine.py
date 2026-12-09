from django.db import transaction
from django.utils import timezone

from apps.accounts.models import UserRole
from apps.approvals.models import (
    ApprovalStep,
    ApprovalStepStatus,
    RequestStatus,
)
from apps.approvals.services.policy_engine import get_latest_fixed_approver_from_policy
from apps.approvals.services.delegation_engine import resolve_delegated_approver
from apps.approvals.services.condition_engine import evaluate_condition_rules
from apps.approvals.services.business_calendar import add_business_hours


def get_active_stage_steps(document_request):
    """Return the first pending stage, including all steps in its parallel group."""

    first_step = (
        document_request.approval_steps.filter(status=ApprovalStepStatus.PENDING)
        .order_by("step_order")
        .first()
    )
    if not first_step:
        return document_request.approval_steps.none()

    if first_step.parallel_group:
        return document_request.approval_steps.filter(
            status=ApprovalStepStatus.PENDING,
            parallel_group=first_step.parallel_group,
        ).order_by("step_order")

    return document_request.approval_steps.filter(pk=first_step.pk)


def get_next_stage_steps(document_request, completed_step):
    """Return every pending step in the next sequential or parallel stage."""

    stage_end = completed_step.step_order
    if completed_step.parallel_group:
        stage_end = max(
            document_request.approval_steps.filter(
                parallel_group=completed_step.parallel_group,
            ).values_list("step_order", flat=True)
        )

    next_step = (
        document_request.approval_steps.filter(
            status=ApprovalStepStatus.PENDING,
            step_order__gt=stage_end,
        )
        .order_by("step_order")
        .first()
    )
    if not next_step:
        return document_request.approval_steps.none()

    if next_step.parallel_group:
        return document_request.approval_steps.filter(
            status=ApprovalStepStatus.PENDING,
            parallel_group=next_step.parallel_group,
        ).order_by("step_order")

    return document_request.approval_steps.filter(pk=next_step.pk)


def build_workflow_snapshot(workflow):
    """Return the immutable workflow definition captured by a request."""

    steps = []
    for step in workflow.steps.select_related(
        "approver_user", "fallback_approver"
    ).order_by("step_order"):
        approver = step.approver_user
        steps.append(
            {
                "step_order": step.step_order,
                "parallel_group": step.parallel_group,
                "quorum_required": step.quorum_required,
                "role_required": step.role_required,
                "approver_user_id": approver.id if approver else None,
                "approver_name": approver.display_name if approver else None,
                "fallback_approver_user_id": step.fallback_approver_id,
                "fallback_approver_name": (
                    step.fallback_approver.display_name
                    if step.fallback_approver_id
                    else None
                ),
                "backup_approver_ids": list(
                    step.backup_approvers.values_list("id", flat=True)
                ),
                "department_based": step.department_based,
                "sla_hours": step.sla_hours,
                "reminder_before_hours": step.reminder_before_hours,
                "is_final_step": step.is_final_step,
                "condition_rules": step.condition_rules,
            }
        )

    return {
        "workflow_id": workflow.id,
        "name": workflow.name,
        "category": workflow.category,
        "version": workflow.version,
        "business_calendar_id": workflow.business_calendar_id,
        "steps": steps,
    }


def find_assigned_approver(document_request, workflow_step):
    """
    Approver assignment priority:

    1. Fixed approver selected in workflow step
    2. Department-based head
    3. Any active user in same organization with required role
    4. Organization admin fallback

    Delegation logic:
    - If selected approver has active delegation today,
      assignment moves to delegate_to user.
    """

    organization = document_request.organization

    if workflow_step.approver_user:
        approver_profile = getattr(workflow_step.approver_user, "profile", None)

        if (
            approver_profile
            and approver_profile.organization_id == organization.id
            and workflow_step.approver_user.is_active
            and approver_profile.is_active
        ):
            return resolve_delegated_approver(
                user=workflow_step.approver_user,
                organization=organization,
            )

    if workflow_step.department_based and document_request.department:
        department_head = document_request.department.head

        if department_head and department_head.is_active:
            head_profile = getattr(department_head, "profile", None)

            if (
                head_profile
                and head_profile.organization_id == organization.id
                and head_profile.is_active
            ):
                return resolve_delegated_approver(
                    user=department_head,
                    organization=organization,
                )

    if workflow_step.fallback_approver:
        fallback_profile = getattr(workflow_step.fallback_approver, "profile", None)
        if (
            fallback_profile
            and fallback_profile.organization_id == organization.id
            and workflow_step.fallback_approver.is_active
            and fallback_profile.is_active
        ):
            return resolve_delegated_approver(
                user=workflow_step.fallback_approver,
                organization=organization,
            )

    role_user_profile = (
        organization.user_profiles.select_related("user")
        .filter(
            role=workflow_step.role_required,
            is_active=True,
            user__is_active=True,
        )
        .order_by("user__full_name", "user__username")
        .first()
    )

    if role_user_profile:
        return resolve_delegated_approver(
            user=role_user_profile.user,
            organization=organization,
        )

    org_admin_profile = (
        organization.user_profiles.select_related("user")
        .filter(
            role=UserRole.ORG_ADMIN,
            is_active=True,
            user__is_active=True,
        )
        .order_by("user__full_name", "user__username")
        .first()
    )

    if org_admin_profile:
        return resolve_delegated_approver(
            user=org_admin_profile.user,
            organization=organization,
        )

    return None

@transaction.atomic
def generate_approval_steps_for_request(document_request):
    """
    Generates ApprovalStep rows from selected ApprovalWorkflow.

    Rules:
    - Request must have workflow
    - Existing generated steps are deleted before regeneration
    - First step becomes current
    - Request moves to IN_REVIEW when steps exist
    - Each generated step gets due_at from workflow step SLA hours
    - Policy fixed approver can override first step approver
    """

    workflow = document_request.workflow

    if not workflow:
        raise ValueError("Approval workflow is required before submission.")

    workflow_steps = list(
        workflow.steps.select_related(
            "approver_user", "fallback_approver"
        ).order_by("step_order")
    )

    if not workflow_steps:
        raise ValueError("Selected workflow does not have approval steps.")

    document_request.approval_steps.all().delete()

    generated_steps = []
    now = timezone.now()
    policy_fixed_approver = get_latest_fixed_approver_from_policy(document_request)
    workflow_snapshot = build_workflow_snapshot(workflow)
    active_workflow_steps = [
        step
        for step in workflow_steps
        if evaluate_condition_rules(document_request, step.condition_rules)
    ]
    if not active_workflow_steps:
        raise ValueError("No workflow steps match this request's conditions.")

    first_active_step = active_workflow_steps[0]
    first_parallel_group = first_active_step.parallel_group
    active_step_ids = {step.id for step in active_workflow_steps}

    for index, workflow_step in enumerate(workflow_steps):
        is_condition_match = workflow_step.id in active_step_ids
        assigned_user = (
            find_assigned_approver(document_request, workflow_step)
            if is_condition_match
            else None
        )

        if policy_fixed_approver and workflow_step.id == first_active_step.id:
            assigned_user = policy_fixed_approver

        is_first_step = is_condition_match and workflow_step.id == first_active_step.id
        if first_parallel_group:
            is_first_step = is_condition_match and workflow_step.parallel_group == first_parallel_group

        approval_step = ApprovalStep.objects.create(
            request=document_request,
            workflow_step=workflow_step,
            step_order=workflow_step.step_order,
            assigned_to=assigned_user,
            role_required=workflow_step.role_required,
            parallel_group=workflow_step.parallel_group,
            quorum_required=workflow_step.quorum_required,
            workflow_version=workflow.version,
            status=(
                ApprovalStepStatus.PENDING
                if is_condition_match
                else ApprovalStepStatus.SKIPPED
            ),
            is_current=is_first_step,
            due_at=(
                add_business_hours(
                    now,
                    workflow_step.sla_hours,
                    workflow.business_calendar,
                )
                if is_condition_match
                else None
            ),
        )

        generated_steps.append(approval_step)

    first_step = min(
        (step for step in generated_steps if step.is_current),
        key=lambda step: step.step_order,
    )

    document_request.status = RequestStatus.IN_REVIEW
    document_request.current_step = first_step.step_order
    document_request.workflow_version = workflow.version
    document_request.workflow_snapshot = workflow_snapshot
    document_request.save(
        update_fields=[
            "status",
            "current_step",
            "workflow_version",
            "workflow_snapshot",
            "updated_at",
        ]
    )

    return generated_steps
