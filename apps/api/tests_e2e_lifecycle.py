from unittest.mock import patch

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import (
    ApprovalStep,
    ApprovalWorkflow,
    ApprovalWorkflowStep,
    DocumentRequest,
    RequestStatus,
)
from apps.audit.models import AuditAction, AuditLog, verify_audit_chain
from apps.organizations.models import Organization


class ApprovalLifecycleE2ETests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Approval Lifecycle Org",
            email="approval-lifecycle@example.com",
        )
        self.requester = self._user(
            "lifecycle-requester",
            "lifecycle-requester@example.com",
            UserRole.ORG_ADMIN,
        )
        self.approver = self._user(
            "lifecycle-approver",
            "lifecycle-approver@example.com",
            UserRole.APPROVER,
        )
        self.workflow = ApprovalWorkflow.objects.create(
            organization=self.organization,
            name="Lifecycle approval workflow",
            created_by=self.requester,
            lifecycle_status=ApprovalWorkflow.LifecycleStatus.PUBLISHED,
        )
        ApprovalWorkflowStep.objects.create(
            workflow=self.workflow,
            step_order=1,
            role_required=UserRole.APPROVER,
            approver_user=self.approver,
            is_final_step=True,
        )

    def _user(self, username, email, role):
        user = User.objects.create_user(
            username=username,
            email=email,
            password="test-password",
        )
        user.profile.organization = self.organization
        user.profile.role = role
        user.profile.save()
        return user

    def _login_api(self, user):
        """Authenticate through Django login and exchange the session for an API token."""

        self.client.defaults.pop("HTTP_AUTHORIZATION", None)
        self.client.logout()
        self.assertTrue(
            self.client.login(
                username=user.username,
                password="test-password",
            )
        )
        issued = self.client.post("/api/v1/auth/token/")
        self.assertEqual(issued.status_code, 201)
        token = issued.json()["token"]
        self.assertTrue(token)
        self.client.defaults["HTTP_AUTHORIZATION"] = f"Token {token}"
        return token

    @patch("apps.api.document_views.queue_document_processing", return_value=None)
    def test_create_upload_submit_approve_and_read_audit_history(self, queue_task):
        self._login_api(self.requester)

        created = self.client.post(
            "/api/v1/requests/",
            {
                "title": "Lifecycle approval request",
                "category": "GENERAL",
                "priority": "HIGH",
                "description": "Golden path smoke test",
                "workflow": self.workflow.pk,
            },
            content_type="application/json",
        )
        self.assertEqual(created.status_code, 201)
        request_id = created.json()["id"]

        uploaded = self.client.post(
            f"/api/v1/requests/{request_id}/attachments/",
            {
                "file": SimpleUploadedFile(
                    "approval.pdf",
                    b"%PDF-1.4\nApproval smoke-test document",
                    content_type="application/pdf",
                ),
            },
        )
        self.assertEqual(uploaded.status_code, 201)
        queue_task.assert_called_once()

        submitted = self.client.post(f"/api/v1/requests/{request_id}/submit/")
        self.assertEqual(submitted.status_code, 200)
        self.assertEqual(submitted.json()["status"], RequestStatus.IN_REVIEW)

        step = ApprovalStep.objects.get(request_id=request_id)
        self.assertEqual(step.assigned_to_id, self.approver.pk)

        self._login_api(self.approver)
        approved = self.client.post(
            f"/api/v1/approval-steps/{step.pk}/approve/",
            {"comment": "Approved by lifecycle smoke test."},
            content_type="application/json",
        )
        self.assertEqual(approved.status_code, 200)
        self.assertEqual(approved.json()["request_status"], RequestStatus.APPROVED)

        self._login_api(self.requester)
        detail = self.client.get(f"/api/v1/requests/{request_id}/")
        self.assertEqual(detail.status_code, 200)
        self.assertEqual(detail.json()["status"], RequestStatus.APPROVED)

        audit = self.client.get(f"/api/v1/requests/{request_id}/audit/")
        self.assertEqual(audit.status_code, 200)
        actions = {item["action"] for item in audit.json()}
        self.assertIn(AuditAction.CREATED, actions)
        self.assertIn(AuditAction.UPLOADED, actions)
        self.assertIn(AuditAction.SUBMITTED, actions)
        self.assertIn(AuditAction.APPROVED, actions)
        self.assertIsNone(
            verify_audit_chain(
                AuditLog.objects.filter(organization=self.organization),
            )
        )
