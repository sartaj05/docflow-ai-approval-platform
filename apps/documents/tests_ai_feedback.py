from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.documents.models import AIEvaluationRun, DocumentAttachment
from apps.documents.services.ai_feedback import compute_model_drift, record_human_feedback
from apps.organizations.models import Organization


class AIFeedbackTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(name="Feedback Org", email="feedback@example.com")
        self.admin = User.objects.create_user(
            username="feedback-admin",
            email="feedback-admin@example.com",
            password="password-123",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.admin,
            title="Feedback request",
        )
        attachment = DocumentAttachment.objects.create(
            request=request,
            file=SimpleUploadedFile("feedback.txt", b"feedback"),
            original_filename="feedback.txt",
            extracted_text="Review this invoice",
        )
        self.evaluation = AIEvaluationRun.objects.create(
            attachment=attachment,
            model_version="review-v1",
            prompt_version="prompt-v1",
            input_sha256="a" * 64,
            output_snapshot={"category": "FINANCE", "risk_level": "LOW"},
            status=AIEvaluationRun.Status.SUCCEEDED,
        )

    def test_feedback_records_disagreement_and_drift_snapshot(self):
        record_human_feedback(
            self.evaluation,
            self.admin,
            score=0.4,
            feedback="Category needs correction.",
            expected_category="LEGAL",
            expected_risk_level="LOW",
        )
        self.evaluation.refresh_from_db()
        self.assertEqual(self.evaluation.status, AIEvaluationRun.Status.REVIEWED)
        self.assertFalse(self.evaluation.is_correct)
        snapshot = compute_model_drift(self.organization, model_version="review-v1")
        self.assertEqual(snapshot.reviewed_count, 1)
        self.assertEqual(snapshot.disagreement_count, 1)
        self.assertEqual(snapshot.disagreement_rate, 1)

    def test_feedback_and_drift_api(self):
        self.client.force_login(self.admin)
        feedback = self.client.post(
            f"/api/v1/ai-governance/evaluations/{self.evaluation.pk}/feedback/",
            {
                "score": 0.9,
                "feedback": "Looks good",
                "expected_category": "FINANCE",
                "expected_risk_level": "LOW",
            },
            content_type="application/json",
        )
        self.assertEqual(feedback.status_code, 200)
        drift = self.client.get("/api/v1/ai-governance/drift/?model_version=review-v1")
        self.assertEqual(drift.status_code, 200)
        self.assertEqual(drift.json()["reviewed_count"], 1)
