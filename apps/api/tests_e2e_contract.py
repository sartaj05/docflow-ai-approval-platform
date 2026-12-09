from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.organizations.models import Organization


class APIContractEndToEndTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="E2E Contract Org",
            email="e2e-contract@example.com",
        )
        self.user = User.objects.create_user(
            username="e2e-admin",
            email="e2e-admin@example.com",
            password="test-password",
        )
        self.user.profile.organization = self.organization
        self.user.profile.role = UserRole.ORG_ADMIN
        self.user.profile.save()
        self.client.force_login(self.user)

    def test_request_create_list_detail_contract_across_v1_and_v2(self):
        response = self.client.post(
            "/api/v1/requests/",
            {
                "title": "End-to-end contract request",
                "category": "PURCHASE",
                "priority": "HIGH",
                "description": "Contract lifecycle coverage",
            },
            content_type="application/json",
        )

        self.assertEqual(response.status_code, 201)
        created = response.json()
        self.assertEqual(created["status"], "DRAFT")
        self.assertTrue(created["request_number"])

        detail = self.client.get(f"/api/v2/requests/{created['id']}/")
        self.assertEqual(detail.status_code, 200)
        self.assertEqual(detail.json()["id"], created["id"])
        self.assertEqual(detail["X-DocFlow-API-Version"], "v2")

        listing = self.client.get("/api/v1/requests/?category=PURCHASE&priority=HIGH")
        self.assertEqual(listing.status_code, 200)
        self.assertEqual(listing.json()["results"][0]["id"], created["id"])

    def test_openapi_contract_contains_new_feature_endpoints(self):
        response = self.client.get("/api/v1/schema/")

        self.assertEqual(response.status_code, 200)
        paths = response.json()["paths"]
        self.assertIn("/requests/{id}/signature/", paths)
        self.assertIn("/requests/{id}/signature/{action}/", paths)
        self.assertIn("/reports/schedules/", paths)
        self.assertIn("/reports/schedules/{id}/", paths)
