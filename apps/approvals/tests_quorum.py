from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import (
    ApprovalStepStatus,
    ApprovalWorkflow,
    ApprovalWorkflowStep,
    DocumentRequest,
    RequestStatus,
)
from apps.approvals.services.action_engine import approve_current_step
from apps.approvals.services.workflow_engine import generate_approval_steps_for_request
from apps.organizations.models import Organization


class QuorumApprovalTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Quorum Org",
            email="quorum@example.com",
        )
        self.requester = User.objects.create_user(
            username="quorum-requester",
            email="quorum-requester@example.com",
            password="password-123",
        )
        self.approvers = []
        for index in range(3):
            user = User.objects.create_user(
                username=f"quorum-approver-{index}",
                email=f"quorum-{index}@example.com",
                password="password-123",
            )
            self.approvers.append(user)
        self.requester.profile.organization = self.organization
        self.requester.profile.role = UserRole.STAFF
        self.requester.profile.save()
        for user in self.approvers:
            user.profile.organization = self.organization
            user.profile.role = UserRole.APPROVER
            user.profile.save()
        self.workflow = ApprovalWorkflow.objects.create(
            organization=self.organization,
            name="Two of Three",
            created_by=self.requester,
        )
        for index, approver in enumerate(self.approvers, start=1):
            ApprovalWorkflowStep.objects.create(
                workflow=self.workflow,
                step_order=index,
                parallel_group=1,
                quorum_required=2,
                approver_user=approver,
            )
        self.document_request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.requester,
            workflow=self.workflow,
            title="Quorum request",
        )

    def test_quorum_keeps_stage_open_until_threshold_is_met(self):
        generate_approval_steps_for_request(self.document_request)
        steps = list(self.document_request.approval_steps.order_by("step_order"))

        approve_current_step(steps[0], self.approvers[0])
        self.document_request.refresh_from_db()
        self.assertEqual(self.document_request.status, RequestStatus.IN_REVIEW)
        self.assertEqual(
            self.document_request.approval_steps.filter(
                status=ApprovalStepStatus.PENDING,
                is_current=True,
            ).count(),
            2,
        )

        approve_current_step(steps[1], self.approvers[1])
        self.document_request.refresh_from_db()
        self.assertEqual(self.document_request.status, RequestStatus.APPROVED)
        self.assertEqual(
            self.document_request.approval_steps.filter(
                status=ApprovalStepStatus.SKIPPED,
            ).count(),
            1,
        )
