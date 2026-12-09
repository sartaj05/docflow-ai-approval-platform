from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import ApprovalWorkflow, ApprovalWorkflowStep
from apps.organizations.models import Organization


class WorkflowBuilderTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(name="Workflow Org", email="workflow@example.com")
        self.admin = User.objects.create_user(username="workflow-admin", email="workflow-admin@example.com", password="test-password")
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        self.client.force_login(self.admin)

    def _payload(self):
        return {
            "name": "Purchase approvals",
            "category": "PURCHASE",
            "description": "Two stage purchase review",
            "steps": [
                {"step_order": 1, "role_required": "DEPARTMENT_HEAD", "sla_hours": 12},
                {"step_order": 2, "role_required": "APPROVER", "parallel_group": 2, "condition_rules": {"all": []}},
            ],
        }

    def test_builder_creates_nested_steps(self):
        response = self.client.post("/api/v1/workflows/manage/", self._payload(), content_type="application/json")
        self.assertEqual(response.status_code, 201)
        workflow = ApprovalWorkflow.objects.get(name="Purchase approvals")
        self.assertEqual(workflow.steps.count(), 2)
        self.assertEqual(workflow.steps.get(step_order=2).parallel_group, 2)

    def test_builder_update_increments_version_and_rejects_duplicate_order(self):
        workflow = ApprovalWorkflow.objects.create(organization=self.organization, name="Existing")
        ApprovalWorkflowStep.objects.create(workflow=workflow, step_order=1)
        invalid = self.client.patch(
            f"/api/v1/workflows/manage/{workflow.pk}/",
            {**self._payload(), "steps": [{"step_order": 1}, {"step_order": 1}]},
            content_type="application/json",
        )
        self.assertEqual(invalid.status_code, 400)
        response = self.client.patch(
            f"/api/v1/workflows/manage/{workflow.pk}/",
            self._payload(), content_type="application/json",
        )
        self.assertEqual(response.status_code, 200)
        workflow.refresh_from_db()
        self.assertGreater(workflow.version, 1)
