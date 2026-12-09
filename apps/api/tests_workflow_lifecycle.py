from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import ApprovalWorkflow, ApprovalWorkflowRevision
from apps.organizations.models import Organization


class WorkflowLifecycleAPITests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Lifecycle Workflow Org",
            email="workflow-lifecycle@example.com",
        )
        self.admin = User.objects.create_user(
            username="workflow-lifecycle-admin",
            email="workflow-lifecycle-admin@example.com",
            password="password-123",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save()
        self.client.force_login(self.admin)

    def test_draft_publish_revision_preview_and_rollback(self):
        response = self.client.post(
            "/api/v1/workflows/manage/",
            data={
                "name": "Lifecycle workflow",
                "lifecycle_status": "DRAFT",
                "steps": [
                    {"step_order": 1, "role_required": "APPROVER"},
                ],
            },
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 201)
        workflow_id = response.json()["id"]
        workflow = ApprovalWorkflow.objects.get(pk=workflow_id)
        self.assertEqual(workflow.lifecycle_status, ApprovalWorkflow.LifecycleStatus.DRAFT)

        revisions = self.client.get(f"/api/v1/workflows/manage/{workflow_id}/revisions/")
        self.assertEqual(revisions.status_code, 200)
        draft_revision_id = revisions.json()[0]["id"]

        published = self.client.post(f"/api/v1/workflows/manage/{workflow_id}/publish/")
        self.assertEqual(published.status_code, 200)
        self.assertEqual(published.json()["lifecycle_status"], "PUBLISHED")

        preview = self.client.post(
            f"/api/v1/workflows/manage/{workflow_id}/preview/",
            data={"revision_id": draft_revision_id, "priority": "HIGH"},
            content_type="application/json",
        )
        self.assertEqual(preview.status_code, 200)
        self.assertEqual(preview.json()["active_step_orders"], [1])

        rollback = self.client.post(
            f"/api/v1/workflows/manage/{workflow_id}/rollback/",
            data={"revision_id": draft_revision_id},
            content_type="application/json",
        )
        self.assertEqual(rollback.status_code, 200)
        workflow.refresh_from_db()
        self.assertEqual(workflow.lifecycle_status, ApprovalWorkflow.LifecycleStatus.DRAFT)
        self.assertTrue(
            ApprovalWorkflowRevision.objects.filter(
                workflow=workflow,
                status=ApprovalWorkflowRevision.Status.DRAFT,
            ).exists()
        )
