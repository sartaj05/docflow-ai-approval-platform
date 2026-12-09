from django.db import transaction
from django.utils import timezone

from apps.approvals.models import (
    ApprovalBackupApprover,
    ApprovalWorkflow,
    ApprovalWorkflowRevision,
    ApprovalWorkflowStep,
)
from apps.approvals.services.workflow_engine import build_workflow_snapshot


@transaction.atomic
def capture_workflow_revision(*, workflow, created_by=None, status=None):
    revision_number = (
        workflow.revisions.order_by("-revision_number")
        .values_list("revision_number", flat=True)
        .first()
        or 0
    ) + 1
    revision_status = status or (
        ApprovalWorkflowRevision.Status.PUBLISHED
        if workflow.lifecycle_status == ApprovalWorkflow.LifecycleStatus.PUBLISHED
        else ApprovalWorkflowRevision.Status.DRAFT
    )
    revision = ApprovalWorkflowRevision.objects.create(
        workflow=workflow,
        revision_number=revision_number,
        status=revision_status,
        snapshot=build_workflow_snapshot(workflow),
        created_by=created_by,
        published_at=timezone.now() if revision_status == ApprovalWorkflowRevision.Status.PUBLISHED else None,
    )
    if revision_status == ApprovalWorkflowRevision.Status.PUBLISHED:
        workflow.revisions.exclude(pk=revision.pk).filter(
            status=ApprovalWorkflowRevision.Status.PUBLISHED,
        ).update(status=ApprovalWorkflowRevision.Status.ARCHIVED)
    return revision


@transaction.atomic
def publish_workflow(*, workflow, published_by=None):
    revision = capture_workflow_revision(
        workflow=workflow,
        created_by=published_by,
        status=ApprovalWorkflowRevision.Status.PUBLISHED,
    )
    workflow.lifecycle_status = ApprovalWorkflow.LifecycleStatus.PUBLISHED
    workflow.is_active = True
    workflow.published_at = timezone.now()
    workflow.published_by = published_by
    workflow.save(update_fields=[
        "lifecycle_status",
        "is_active",
        "published_at",
        "published_by",
        "updated_at",
    ])
    return revision


@transaction.atomic
def restore_workflow_revision(*, workflow, revision, restored_by=None):
    if revision.workflow_id != workflow.pk:
        raise ValueError("The revision does not belong to this workflow.")
    snapshot = revision.snapshot or {}
    steps = snapshot.get("steps") or []
    if not steps:
        raise ValueError("The selected revision has no workflow steps.")

    workflow.steps.all().delete()
    created_steps = []
    for item in steps:
        created_steps.append(
            ApprovalWorkflowStep.objects.create(
                workflow=workflow,
                step_order=item["step_order"],
                parallel_group=item.get("parallel_group", 0),
                quorum_required=item.get("quorum_required", 0),
                role_required=item.get("role_required", "APPROVER"),
                approver_user_id=item.get("approver_user_id"),
                fallback_approver_id=item.get("fallback_approver_user_id"),
                department_based=item.get("department_based", False),
                sla_hours=item.get("sla_hours", 24),
                reminder_before_hours=item.get("reminder_before_hours", 4),
                is_final_step=item.get("is_final_step", False),
                condition_rules=item.get("condition_rules", {}),
            )
        )
    for created, item in zip(created_steps, steps):
        ApprovalBackupApprover.objects.bulk_create([
            ApprovalBackupApprover(
                workflow_step=created,
                approver_id=user_id,
                priority=priority,
            )
            for priority, user_id in enumerate(item.get("backup_approver_ids", []))
            if user_id
        ])

    workflow.name = snapshot.get("name", workflow.name)
    workflow.category = snapshot.get("category", workflow.category)
    workflow.business_calendar_id = snapshot.get(
        "business_calendar_id",
        workflow.business_calendar_id,
    )
    workflow.version = max(workflow.version, revision.revision_number)
    workflow.lifecycle_status = ApprovalWorkflow.LifecycleStatus.DRAFT
    workflow.is_active = True
    workflow.save(update_fields=[
        "version",
        "lifecycle_status",
        "is_active",
        "updated_at",
    ])
    return capture_workflow_revision(
        workflow=workflow,
        created_by=restored_by,
        status=ApprovalWorkflowRevision.Status.DRAFT,
    )
