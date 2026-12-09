from datetime import timedelta

from django.test import TestCase
from django.utils import timezone

from apps.accounts.models import User, UserRole
from apps.approvals.models import (
    ApprovalBackupApprover,
    ApprovalWorkflow,
    ApprovalWorkflowStep,
    DocumentRequest,
)
from apps.approvals.services.auto_reassignment import reassign_overdue_steps
from apps.approvals.services.workflow_engine import generate_approval_steps_for_request
from apps.organizations.models import Organization


class ApprovalReassignmentTests(TestCase):
    def test_overdue_steps_rotate_through_fallback_and_backup_approvers(self):
        organization = Organization.objects.create(name="Rotation Org", email="rotation@example.com")
        users = []
        for index in range(4):
            user = User.objects.create_user(
                username=f"rotation-{index}",
                email=f"rotation-{index}@example.com",
                password="password-123",
            )
            user.profile.organization = organization
            user.profile.role = UserRole.APPROVER
            user.profile.save()
            users.append(user)
        workflow = ApprovalWorkflow.objects.create(
            organization=organization,
            name="Rotation workflow",
            created_by=users[0],
        )
        workflow_step = ApprovalWorkflowStep.objects.create(
            workflow=workflow,
            step_order=1,
            approver_user=users[0],
            fallback_approver=users[1],
        )
        ApprovalBackupApprover.objects.create(
            workflow_step=workflow_step,
            approver=users[2],
            priority=1,
        )
        request = DocumentRequest.objects.create(
            organization=organization,
            created_by=users[0],
            workflow=workflow,
            title="Rotation request",
        )
        generate_approval_steps_for_request(request)
        step = request.approval_steps.get()
        step.due_at = timezone.now() - timedelta(hours=1)
        step.save(update_fields=["due_at"])

        first = reassign_overdue_steps()
        step.refresh_from_db()
        self.assertEqual(first["reassigned"], 1)
        self.assertEqual(step.assigned_to_id, users[1].id)

        step.due_at = timezone.now() - timedelta(hours=1)
        step.save(update_fields=["due_at"])
        second = reassign_overdue_steps(now=timezone.now() + timedelta(hours=2))
        step.refresh_from_db()
        self.assertEqual(second["reassigned"], 1)
        self.assertEqual(step.assigned_to_id, users[2].id)
        self.assertEqual(step.reassignments.count(), 2)
