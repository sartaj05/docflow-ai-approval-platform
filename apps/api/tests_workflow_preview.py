from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import ApprovalWorkflow, ApprovalWorkflowStep
from apps.organizations.models import Organization


class WorkflowPreviewTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(name="Preview Org", email="preview@example.com")
        self.admin = User.objects.create_user(username="preview-admin", email="preview-admin@example.com", password="test-password")
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        self.workflow = ApprovalWorkflow.objects.create(
            organization=self.organization, name="Conditional workflow"
        )
        ApprovalWorkflowStep.objects.create(
            workflow=self.workflow, step_order=1, role_required="APPROVER",
            condition_rules={"field": "priority", "operator": "eq", "value": "URGENT"},
        )
        ApprovalWorkflowStep.objects.create(
            workflow=self.workflow, step_order=2, parallel_group=2, role_required="APPROVER"
        )
        ApprovalWorkflowStep.objects.create(
            workflow=self.workflow, step_order=3, parallel_group=2, role_required="AUDITOR"
        )
        self.client.force_login(self.admin)

    def test_preview_reports_conditional_and_parallel_stages(self):
        response = self.client.post(
            f"/api/v1/workflows/manage/{self.workflow.pk}/preview/",
            {"priority": "URGENT"}, content_type="application/json",
        )
        self.assertEqual(response.status_code, 200)
        payload = response.json()
        self.assertEqual(payload["active_step_orders"], [1, 2, 3])
        self.assertEqual(payload["stages"][1]["mode"], "parallel")
        self.assertEqual(payload["stages"][1]["step_orders"], [2, 3])

    def test_preview_skips_non_matching_condition(self):
        response = self.client.post(
            f"/api/v1/workflows/manage/{self.workflow.pk}/preview/",
            {"priority": "LOW"}, content_type="application/json",
        )
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["skipped_step_orders"], [1])
