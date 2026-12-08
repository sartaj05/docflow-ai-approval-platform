from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import (
    ApprovalPolicy,
    ApprovalStepStatus,
    ApprovalWorkflow,
    ApprovalWorkflowStep,
    DocumentRequest,
    RequestCategory,
    RequestPriority,
    RequestStatus,
    RequestTemplate,
    RiskLevel,
)
from apps.approvals.services.action_engine import approve_current_step
from apps.approvals.services.workflow_engine import generate_approval_steps_for_request
from apps.approvals.services.policy_engine import simulate_policy_rules
from apps.approvals.services.condition_engine import evaluate_condition_rules
from apps.approvals.services.sla_engine import get_escalation_user
from apps.organizations.models import Organization


class ParallelApprovalWorkflowTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Parallel Approvals Org",
            email="parallel@example.com",
        )
        self.requester = User.objects.create_user(
            username="requester",
            email="requester@example.com",
            password="test-password",
        )
        self.approver_one = User.objects.create_user(
            username="approver-one",
            email="approver-one@example.com",
            password="test-password",
        )
        self.approver_two = User.objects.create_user(
            username="approver-two",
            email="approver-two@example.com",
            password="test-password",
        )
        self.final_approver = User.objects.create_user(
            username="final-approver",
            email="final-approver@example.com",
            password="test-password",
        )

        for user, role in [
            (self.requester, UserRole.STAFF),
            (self.approver_one, UserRole.APPROVER),
            (self.approver_two, UserRole.APPROVER),
            (self.final_approver, UserRole.APPROVER),
        ]:
            user.profile.organization = self.organization
            user.profile.role = role
            user.profile.save()

        self.workflow = ApprovalWorkflow.objects.create(
            organization=self.organization,
            name="Parallel Purchase Workflow",
            created_by=self.requester,
        )
        ApprovalWorkflowStep.objects.create(
            workflow=self.workflow,
            step_order=1,
            parallel_group=1,
            approver_user=self.approver_one,
        )
        ApprovalWorkflowStep.objects.create(
            workflow=self.workflow,
            step_order=2,
            parallel_group=1,
            approver_user=self.approver_two,
        )
        ApprovalWorkflowStep.objects.create(
            workflow=self.workflow,
            step_order=3,
            approver_user=self.final_approver,
            is_final_step=True,
        )
        self.document_request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.requester,
            workflow=self.workflow,
            title="Parallel purchase approval",
        )

    def test_parallel_group_waits_for_all_approvers_before_next_step(self):
        generate_approval_steps_for_request(self.document_request)
        steps = list(self.document_request.approval_steps.order_by("step_order"))

        self.assertEqual(
            {step.step_order for step in steps if step.is_current},
            {1, 2},
        )
        self.assertEqual(self.document_request.status, RequestStatus.IN_REVIEW)

        approve_current_step(steps[0], self.approver_one)
        self.document_request.refresh_from_db()
        steps[1].refresh_from_db()
        steps[2].refresh_from_db()

        self.assertEqual(self.document_request.status, RequestStatus.IN_REVIEW)
        self.assertTrue(steps[1].is_current)
        self.assertFalse(steps[2].is_current)

        approve_current_step(steps[1], self.approver_two)
        self.document_request.refresh_from_db()
        steps[2].refresh_from_db()

        self.assertEqual(self.document_request.current_step, 3)
        self.assertEqual(steps[2].status, ApprovalStepStatus.PENDING)
        self.assertTrue(steps[2].is_current)

        approve_current_step(steps[2], self.final_approver)
        self.document_request.refresh_from_db()
        self.assertEqual(self.document_request.status, RequestStatus.APPROVED)

    def test_request_keeps_workflow_version_snapshot_after_workflow_changes(self):
        generate_approval_steps_for_request(self.document_request)
        self.document_request.refresh_from_db()
        original_version = self.document_request.workflow_version
        original_snapshot = self.document_request.workflow_snapshot
        original_step_versions = set(
            self.document_request.approval_steps.values_list(
                "workflow_version",
                flat=True,
            )
        )

        workflow_step = self.workflow.steps.get(step_order=1)
        workflow_step.sla_hours = 48
        workflow_step.save()
        self.workflow.refresh_from_db()

        self.assertGreater(self.workflow.version, original_version)
        self.document_request.refresh_from_db()
        self.assertEqual(self.document_request.workflow_version, original_version)
        self.assertEqual(self.document_request.workflow_snapshot, original_snapshot)
        self.assertEqual(original_step_versions, {original_version})

    def test_conditions_skip_non_matching_branch(self):
        self.document_request.ai_extracted_data = {"amount": "2500"}
        self.document_request.save(update_fields=["ai_extracted_data", "updated_at"])
        conditional_step = self.workflow.steps.get(step_order=1)
        conditional_step.condition_rules = {
            "all": [{"field": "amount", "operator": "gte", "value": 10000}]
        }
        conditional_step.save()

        self.assertFalse(
            evaluate_condition_rules(
                self.document_request,
                {"field": "amount", "operator": "gte", "value": 10000},
            )
        )
        generate_approval_steps_for_request(self.document_request)
        skipped = self.document_request.approval_steps.get(step_order=1)
        self.assertEqual(skipped.status, ApprovalStepStatus.SKIPPED)
        self.assertEqual(
            self.document_request.approval_steps.filter(is_current=True).count(),
            1,
        )

    def test_fallback_approver_is_selected_for_escalation(self):
        fallback = User.objects.create_user(
            username="fallback-approver",
            email="fallback@example.com",
            password="test-password",
        )
        fallback.profile.organization = self.organization
        fallback.profile.role = UserRole.APPROVER
        fallback.profile.save()
        workflow_step = self.workflow.steps.get(step_order=3)
        workflow_step.fallback_approver = fallback
        workflow_step.save()

        generate_approval_steps_for_request(self.document_request)
        approval_step = self.document_request.approval_steps.get(step_order=3)
        self.assertEqual(get_escalation_user(approval_step), fallback)


class PolicySimulationTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Policy Simulation Org",
            email="policy-simulation@example.com",
        )
        self.policy = ApprovalPolicy.objects.create(
            organization=self.organization,
            name="High Risk Purchase",
            category=RequestCategory.PURCHASE,
            min_amount=1000,
            risk_level=RiskLevel.HIGH,
            priority=RequestPriority.HIGH,
            is_active=False,
        )

    def test_simulation_can_test_inactive_policy_without_writing_history(self):
        result = simulate_policy_rules(
            self.organization,
            amount="2500",
            category=RequestCategory.PURCHASE,
            priority=RequestPriority.HIGH,
            risk_level=RiskLevel.HIGH,
            policy=self.policy,
        )

        self.assertTrue(result["matched_policy"]["matched"])
        self.assertEqual(result["matched_policy"]["policy_id"], self.policy.id)
        self.assertFalse(
            self.organization.document_requests.exists()
        )


class RequestTemplateTests(TestCase):
    def test_template_stores_reusable_request_defaults(self):
        organization = Organization.objects.create(
            name="Template Org",
            email="templates@example.com",
        )
        template = RequestTemplate.objects.create(
            organization=organization,
            name="Vendor Payment",
            title="Vendor payment request",
            category=RequestCategory.VENDOR_PAYMENT,
            priority=RequestPriority.HIGH,
            description="Use this template for recurring vendor payments.",
        )

        self.assertEqual(template.category, RequestCategory.VENDOR_PAYMENT)
        self.assertTrue(template.is_active)
