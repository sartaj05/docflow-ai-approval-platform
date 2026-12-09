from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest, RequestPriority
from apps.documents.models import DocumentAttachment
from apps.organizations.models import Organization


class RiskAssessmentTests(TestCase):
    def setUp(self):
        organization = Organization.objects.create(name="Risk Org", email="risk@example.com")
        self.user = User.objects.create_user(username="risk-user", email="risk@example.com", password="test-password")
        self.user.profile.organization = organization
        self.user.profile.role = UserRole.ORG_ADMIN
        self.user.profile.save(update_fields=["organization", "role", "updated_at"])
        self.request = DocumentRequest.objects.create(
            organization=organization, created_by=self.user, title="Urgent medical request",
            category="MEDICAL", priority=RequestPriority.URGENT,
            ai_extracted_data={"amount": "150000"},
        )
        DocumentAttachment.objects.create(
            request=self.request, uploaded_by=self.user, original_filename="medical.pdf",
            file_type="pdf", file_size=10, extracted_text="Sensitive details",
        )
        self.client.force_login(self.user)

    def test_risk_assessment_returns_explainable_factors(self):
        response = self.client.post(f"/api/v1/requests/{self.request.pk}/risk-assessment/", {}, content_type="application/json")
        self.assertEqual(response.status_code, 200)
        payload = response.json()
        self.assertEqual(payload["level"], "HIGH")
        self.assertTrue(any(item["code"] == "URGENT_PRIORITY" and item["triggered"] for item in payload["factors"]))
        self.request.refresh_from_db()
        self.assertEqual(self.request.risk_level, "HIGH")
