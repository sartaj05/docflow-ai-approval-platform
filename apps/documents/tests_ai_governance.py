from unittest.mock import patch

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.documents.models import AIEvaluationRun, AIModelConfig, AIPromptTemplate, DocumentAttachment
from apps.documents.services.ai_processor import process_attachment_with_ai
from apps.organizations.models import Organization


class AIGovernanceTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(name="AI Governance Org", email="governance@example.com")
        self.admin = User.objects.create_user(
            username="ai-admin",
            email="ai-admin@example.com",
            password="password-123",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save()
        self.client.force_login(self.admin)

    def test_prompt_and_model_versions_are_scoped_and_exposed(self):
        prompt = self.client.post(
            "/api/v1/ai-governance/prompts/",
            data={"name": "document-review", "system_prompt": "Review v1", "is_active": True},
            content_type="application/json",
        )
        self.assertEqual(prompt.status_code, 201)
        prompt_id = prompt.json()["id"]
        model = self.client.post(
            "/api/v1/ai-governance/models/",
            data={"model_name": "review-model", "prompt_id": prompt_id, "is_active": True},
            content_type="application/json",
        )
        self.assertEqual(model.status_code, 201)
        self.assertTrue(AIModelConfig.objects.get(pk=model.json()["id"]).is_active)

    @patch("apps.documents.services.ai_processor.analyze_document_text")
    def test_processing_records_the_active_model_and_prompt_versions(self, analyze):
        prompt = AIPromptTemplate.objects.create(
            organization=self.organization,
            name="document-review",
            version=3,
            system_prompt="Review v3",
            is_active=True,
        )
        model = AIModelConfig.objects.create(
            organization=self.organization,
            provider="openai",
            model_name="review-model-v2",
            prompt=prompt,
            is_active=True,
        )
        request = DocumentRequest.objects.create(
            organization=self.organization,
            title="AI version request",
            category="GENERAL",
        )
        attachment = DocumentAttachment.objects.create(
            request=request,
            file=SimpleUploadedFile("ai.pdf", b"%PDF-ai"),
            original_filename="ai.pdf",
            extracted_text="A document to review.",
        )
        analyze.return_value = {
            "summary": "Reviewed",
            "category": "GENERAL",
            "extracted_fields": {},
            "risk_level": "LOW",
            "risk_notes": "",
            "confidence": 0.95,
        }
        result = process_attachment_with_ai(attachment=attachment)
        self.assertTrue(result["success"])
        evaluation = AIEvaluationRun.objects.get(attachment=attachment)
        self.assertEqual(evaluation.model_version, "review-model-v2")
        self.assertEqual(evaluation.prompt_version, "document-review:v3")
