from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import (
    DocumentRequest,
    RequestCategory,
    RequestPriority,
    RequestStatus,
    RiskLevel,
)
from apps.organizations.models import Organization
from apps.search_app.services.search_engine import build_global_search_results


class AdvancedSearchTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Search Index Org",
            email="search-index@example.com",
        )
        self.user = User.objects.create_user(
            username="search-admin",
            email="search-admin@example.com",
            password="test-password",
        )
        self.user.profile.organization = self.organization
        self.user.profile.role = UserRole.ORG_ADMIN
        self.user.profile.save()
        DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.user,
            title="Budget approval",
            description="Annual procurement budget",
            category=RequestCategory.PURCHASE,
            priority=RequestPriority.URGENT,
            status=RequestStatus.IN_REVIEW,
            risk_level=RiskLevel.HIGH,
        )
        DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.user,
            title="Leave request",
            description="Annual leave balance",
            category=RequestCategory.LEAVE,
            priority=RequestPriority.LOW,
            status=RequestStatus.APPROVED,
            risk_level=RiskLevel.LOW,
        )

    def test_full_text_query_and_advanced_request_filters(self):
        results = build_global_search_results(
            self.user,
            {
                "q": "budget",
                "search_type": "requests",
                "status": "IN_REVIEW",
                "risk_level": "HIGH",
                "category": RequestCategory.PURCHASE,
                "priority": RequestPriority.URGENT,
                "department": None,
                "date_from": None,
                "date_to": None,
            },
        )

        self.assertEqual(results["counts"]["requests"], 1)
        self.assertEqual(results["requests"][0].title, "Budget approval")

    def test_search_api_accepts_category_and_priority_filters(self):
        self.client.force_login(self.user)
        response = self.client.get(
            "/api/v1/search/",
            {
                "search_type": "requests",
                "category": RequestCategory.PURCHASE,
                "priority": RequestPriority.URGENT,
            },
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["counts"]["requests"], 1)
        self.assertEqual(response.json()["requests"][0]["title"], "Budget approval")
