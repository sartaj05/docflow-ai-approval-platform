from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.organizations.models import Organization
from apps.api.models import IdempotencyKey


class OrganizationAuthorizationTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Authorization Org",
            email="authorization@example.com",
        )
        self.other_organization = Organization.objects.create(
            name="Other Authorization Org",
            email="other-authorization@example.com",
        )
        self.staff = self._user("staff", self.organization, UserRole.STAFF)
        self.admin = self._user("admin", self.organization, UserRole.ORG_ADMIN)
        self.other_staff = self._user(
            "other-staff",
            self.other_organization,
            UserRole.STAFF,
        )
        self.staff_request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.staff,
            title="Staff request",
        )
        self.admin_request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.admin,
            title="Admin request",
        )
        self.other_request = DocumentRequest.objects.create(
            organization=self.other_organization,
            created_by=self.other_staff,
            title="Other organization request",
        )

    def _user(self, username, organization, role):
        user = User.objects.create_user(
            username=username,
            email=f"{username}@example.com",
            password="test-password",
        )
        user.profile.organization = organization
        user.profile.role = role
        user.profile.save()
        return user

    def test_staff_sees_only_own_requests(self):
        self.client.force_login(self.staff)

        response = self.client.get("/api/v1/requests/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["count"], 1)
        self.assertEqual(response.json()["results"][0]["id"], self.staff_request.id)

    def test_org_admin_sees_requests_in_own_organization_only(self):
        self.client.force_login(self.admin)

        response = self.client.get("/api/v1/requests/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["count"], 2)
        self.assertNotIn(
            self.other_request.id,
            [item["id"] for item in response.json()["results"]],
        )

    def test_cross_organization_request_detail_is_not_found(self):
        self.client.force_login(self.staff)

        response = self.client.get(f"/api/v1/requests/{self.other_request.id}/")

        self.assertEqual(response.status_code, 404)

    def test_inactive_profile_cannot_use_workspace_api(self):
        self.staff.profile.is_active = False
        self.staff.profile.save(update_fields=["is_active", "updated_at"])
        self.client.force_login(self.staff)

        response = self.client.get("/api/v1/requests/")

        self.assertEqual(response.status_code, 403)

    def test_request_create_replays_with_idempotency_key(self):
        self.client.force_login(self.staff)
        payload = {
            "title": "Idempotent request",
            "category": "GENERAL",
            "priority": "MEDIUM",
            "description": "Created once",
        }
        first = self.client.post(
            "/api/v1/requests/",
            payload,
            content_type="application/json",
            HTTP_IDEMPOTENCY_KEY="request-create-1",
        )
        second = self.client.post(
            "/api/v1/requests/",
            payload,
            content_type="application/json",
            HTTP_IDEMPOTENCY_KEY="request-create-1",
        )
        self.assertEqual(first.status_code, 201)
        self.assertEqual(second.status_code, 201)
        self.assertEqual(second.json()["id"], first.json()["id"])
        self.assertEqual(IdempotencyKey.objects.filter(user=self.staff).count(), 1)
