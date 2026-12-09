from django.db import transaction
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import User, UserRole
from apps.accounts.services.access_control import is_delegated_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.approvals.models import ApprovalBackupApprover, ApprovalBusinessCalendar, ApprovalWorkflow, ApprovalWorkflowRevision, ApprovalWorkflowStep
from apps.approvals.services.workflow_preview import preview_workflow, preview_workflow_definition
from apps.api.identity_views import is_org_admin


WORKFLOW_ROLES = {
    "ORG_ADMIN", "DEPARTMENT_HEAD", "STAFF", "APPROVER", "AUDITOR",
}


def _workflow_data(workflow):
    return {
        "id": workflow.pk,
        "name": workflow.name,
        "category": workflow.category,
        "description": workflow.description,
        "business_calendar_id": workflow.business_calendar_id,
        "version": workflow.version,
        "is_active": workflow.is_active,
        "lifecycle_status": workflow.lifecycle_status,
        "published_at": workflow.published_at,
        "steps": [
            {
                "id": step.pk,
                "step_order": step.step_order,
                "parallel_group": step.parallel_group,
                "quorum_required": step.quorum_required,
                "role_required": step.role_required,
                "approver_user_id": step.approver_user_id,
                "fallback_approver_id": step.fallback_approver_id,
                "backup_approver_ids": list(step.backup_approvers.values_list("id", flat=True)),
                "department_based": step.department_based,
                "sla_hours": step.sla_hours,
                "reminder_before_hours": step.reminder_before_hours,
                "is_final_step": step.is_final_step,
                "condition_rules": step.condition_rules,
            }
            for step in workflow.steps.select_related("approver_user", "fallback_approver").all()
        ],
    }


def _manager_allowed(user, organization):
    return bool(
        organization
        and (is_org_admin(user) or is_delegated_admin(user, organization, "workflows.manage"))
    )


def _parse_steps(payload, organization):
    steps = payload.get("steps")
    if not isinstance(steps, list) or not steps:
        raise ValueError("At least one workflow step is required.")
    orders = [int(item.get("step_order", 0)) for item in steps]
    if any(order < 1 for order in orders) or len(set(orders)) != len(orders):
        raise ValueError("step_order values must be positive and unique.")
    backup_ids = {
        int(backup_id)
        for item in steps
        for backup_id in item.get("backup_approver_ids", [])
        if backup_id
    }
    users = {
        user.pk: user
        for user in User.objects.filter(
            pk__in={item.get("approver_user_id") for item in steps}
            | {item.get("fallback_approver_id") for item in steps}
            | backup_ids,
            profile__organization=organization,
            is_active=True,
        )
    }
    parsed = []
    for item in sorted(steps, key=lambda value: int(value.get("step_order", 0))):
        role = str(item.get("role_required", "APPROVER")).upper()
        if role not in WORKFLOW_ROLES:
            raise ValueError("role_required is not supported.")
        approver_id = item.get("approver_user_id")
        fallback_id = item.get("fallback_approver_id")
        backup_ids_for_step = [
            int(value) for value in item.get("backup_approver_ids", []) if value
        ]
        if approver_id and int(approver_id) not in users:
            raise ValueError("approver_user_id must belong to the organization.")
        if fallback_id and int(fallback_id) not in users:
            raise ValueError("fallback_approver_id must belong to the organization.")
        if any(value not in users for value in backup_ids_for_step):
            raise ValueError("backup_approver_ids must belong to the organization.")
        rules = item.get("condition_rules", {})
        if not isinstance(rules, dict):
            raise ValueError("condition_rules must be a JSON object.")
        parsed.append({
            "step_order": int(item["step_order"]),
            "parallel_group": max(0, int(item.get("parallel_group", 0))),
            "quorum_required": max(0, int(item.get("quorum_required", 0))),
            "role_required": role,
            "approver_user_id": int(approver_id) if approver_id else None,
            "fallback_approver_id": int(fallback_id) if fallback_id else None,
            "backup_approver_ids": backup_ids_for_step,
            "department_based": bool(item.get("department_based", False)),
            "sla_hours": max(1, int(item.get("sla_hours", 24))),
            "reminder_before_hours": max(0, int(item.get("reminder_before_hours", 4))),
            "is_final_step": bool(item.get("is_final_step", False)),
            "condition_rules": rules,
        })
    return parsed


def _workflow_values(request, organization):
    name = str(request.data.get("name", "")).strip()
    if not name:
        raise ValueError("name is required.")
    calendar_id = request.data.get("business_calendar_id")
    calendar = None
    if calendar_id:
        calendar = ApprovalBusinessCalendar.objects.filter(
            pk=calendar_id, organization=organization, is_active=True,
        ).first()
        if not calendar:
            raise ValueError("business_calendar_id must belong to the organization.")
    lifecycle_status = str(
        request.data.get(
            "lifecycle_status",
            ApprovalWorkflow.LifecycleStatus.PUBLISHED,
        )
    ).upper()
    if lifecycle_status not in ApprovalWorkflow.LifecycleStatus.values:
        raise ValueError("lifecycle_status must be DRAFT, PUBLISHED, or ARCHIVED.")
    return {
        "name": name,
        "category": str(request.data.get("category", "GENERAL")).upper(),
        "description": str(request.data.get("description", "")),
        "business_calendar": calendar,
        "lifecycle_status": lifecycle_status,
    }


class WorkflowBuilderView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        if not _manager_allowed(request.user, organization):
            return Response({"detail": "Workflow administration is not allowed."}, status=403)
        workflows = ApprovalWorkflow.objects.filter(organization=organization).prefetch_related("steps")
        return Response([_workflow_data(workflow) for workflow in workflows])

    @transaction.atomic
    def post(self, request):
        organization = get_user_organization(request.user)
        if not _manager_allowed(request.user, organization):
            return Response({"detail": "Workflow administration is not allowed."}, status=403)
        try:
            values = _workflow_values(request, organization)
            steps = _parse_steps(request.data, organization)
        except (TypeError, ValueError) as error:
            return Response({"detail": str(error)}, status=400)
        workflow = ApprovalWorkflow.objects.create(
            organization=organization, created_by=request.user, **values,
        )
        workflow_steps = ApprovalWorkflowStep.objects.bulk_create([
            ApprovalWorkflowStep(
                workflow=workflow,
                **{key: value for key, value in step.items() if key != "backup_approver_ids"},
            )
            for step in steps
        ])
        for workflow_step, step in zip(workflow_steps, steps):
            ApprovalBackupApprover.objects.bulk_create([
                ApprovalBackupApprover(
                    workflow_step=workflow_step,
                    approver_id=backup_id,
                    priority=priority,
                )
                for priority, backup_id in enumerate(step["backup_approver_ids"])
            ])
        from apps.approvals.services.workflow_lifecycle import capture_workflow_revision
        capture_workflow_revision(
            workflow=workflow,
            created_by=request.user,
            status=(
                ApprovalWorkflowRevision.Status.PUBLISHED
                if workflow.lifecycle_status == ApprovalWorkflow.LifecycleStatus.PUBLISHED
                else ApprovalWorkflowRevision.Status.DRAFT
            ),
        )
        return Response(_workflow_data(workflow), status=201)


class WorkflowBuilderDetailView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def _get(self, request, pk):
        organization = get_user_organization(request.user)
        workflow = ApprovalWorkflow.objects.filter(
            pk=pk, organization=organization,
        ).prefetch_related("steps").first()
        if not workflow:
            return None, organization, Response({"detail": "Workflow not found."}, status=404)
        if not _manager_allowed(request.user, organization):
            return None, organization, Response({"detail": "Workflow administration is not allowed."}, status=403)
        return workflow, organization, None

    @transaction.atomic
    def patch(self, request, pk):
        workflow, organization, error = self._get(request, pk)
        if error:
            return error
        try:
            values = _workflow_values(request, organization)
            steps = _parse_steps(request.data, organization)
        except (TypeError, ValueError) as exc:
            return Response({"detail": str(exc)}, status=400)
        for field, value in values.items():
            setattr(workflow, field, value)
        workflow.version += 1
        workflow.save(update_fields=[*values.keys(), "version", "updated_at"])
        workflow.steps.all().delete()
        workflow_steps = ApprovalWorkflowStep.objects.bulk_create([
            ApprovalWorkflowStep(
                workflow=workflow,
                **{key: value for key, value in step.items() if key != "backup_approver_ids"},
            )
            for step in steps
        ])
        for workflow_step, step in zip(workflow_steps, steps):
            ApprovalBackupApprover.objects.bulk_create([
                ApprovalBackupApprover(
                    workflow_step=workflow_step,
                    approver_id=backup_id,
                    priority=priority,
                )
                for priority, backup_id in enumerate(step["backup_approver_ids"])
            ])
        from apps.approvals.services.workflow_lifecycle import capture_workflow_revision
        capture_workflow_revision(
            workflow=workflow,
            created_by=request.user,
            status=(
                ApprovalWorkflowRevision.Status.PUBLISHED
                if workflow.lifecycle_status == ApprovalWorkflow.LifecycleStatus.PUBLISHED
                else ApprovalWorkflowRevision.Status.DRAFT
            ),
        )
        workflow.refresh_from_db()
        return Response(_workflow_data(workflow))

    def delete(self, request, pk):
        workflow, _organization, error = self._get(request, pk)
        if error:
            return error
        workflow.is_active = False
        workflow.save(update_fields=["is_active", "updated_at"])
        return Response(status=204)


class WorkflowPreviewView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, pk):
        organization = get_user_organization(request.user)
        workflow = ApprovalWorkflow.objects.filter(
            pk=pk, organization=organization, is_active=True,
        ).first()
        if not workflow:
            return Response({"detail": "Workflow not found."}, status=404)
        if not _manager_allowed(request.user, organization):
            return Response({"detail": "Workflow simulation is not allowed."}, status=403)
        values = request.data if isinstance(request.data, dict) else {}
        revision_id = request.data.get("revision_id")
        if revision_id:
            revision = ApprovalWorkflowRevision.objects.filter(
                pk=revision_id,
                workflow=workflow,
            ).first()
            if not revision:
                return Response({"detail": "Workflow revision not found."}, status=404)
            from types import SimpleNamespace
            snapshot = revision.snapshot or {}
            steps = [
                SimpleNamespace(pk=step.get("step_order"), **step)
                for step in snapshot.get("steps", [])
            ]
            return Response(preview_workflow_definition(
                workflow_id=workflow.pk,
                workflow_version=revision.revision_number,
                steps=steps,
                values=values,
            ))
        return Response(preview_workflow(workflow, values))


class WorkflowRevisionView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request, pk):
        organization = get_user_organization(request.user)
        workflow = ApprovalWorkflow.objects.filter(pk=pk, organization=organization).first()
        if not workflow or not _manager_allowed(request.user, organization):
            return Response({"detail": "Workflow not found."}, status=404)
        return Response([
            {
                "id": revision.pk,
                "revision_number": revision.revision_number,
                "status": revision.status,
                "created_by_id": revision.created_by_id,
                "published_at": revision.published_at,
                "created_at": revision.created_at,
            }
            for revision in workflow.revisions.select_related("created_by").all()
        ])


class WorkflowPublishView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    @transaction.atomic
    def post(self, request, pk):
        organization = get_user_organization(request.user)
        workflow = ApprovalWorkflow.objects.filter(pk=pk, organization=organization).first()
        if not workflow or not _manager_allowed(request.user, organization):
            return Response({"detail": "Workflow not found."}, status=404)
        from apps.approvals.services.workflow_lifecycle import publish_workflow
        revision = publish_workflow(workflow=workflow, published_by=request.user)
        return Response({
            "workflow_id": workflow.pk,
            "lifecycle_status": workflow.lifecycle_status,
            "revision_id": revision.pk,
            "revision_number": revision.revision_number,
        })


class WorkflowRollbackView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    @transaction.atomic
    def post(self, request, pk):
        organization = get_user_organization(request.user)
        workflow = ApprovalWorkflow.objects.filter(pk=pk, organization=organization).first()
        if not workflow or not _manager_allowed(request.user, organization):
            return Response({"detail": "Workflow not found."}, status=404)
        revision = ApprovalWorkflowRevision.objects.filter(
            pk=request.data.get("revision_id"),
            workflow=workflow,
        ).first()
        if not revision:
            return Response({"detail": "Workflow revision not found."}, status=404)
        from apps.approvals.services.workflow_lifecycle import restore_workflow_revision
        restored = restore_workflow_revision(
            workflow=workflow,
            revision=revision,
            restored_by=request.user,
        )
        return Response({
            "workflow_id": workflow.pk,
            "lifecycle_status": workflow.lifecycle_status,
            "restored_revision_id": revision.pk,
            "draft_revision_id": restored.pk,
        })
