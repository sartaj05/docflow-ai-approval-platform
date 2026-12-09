from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.organizations.models import Organization


class ResourcePermissionTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Permissions Org", email="permissions@example.com"
        )
        self.admin = self._user("permissions-admin", UserRole.ORG_ADMIN)
        self.staff = self._user("permissions-staff", UserRole.STAFF)
        self.request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.admin,
            title="Restricted request",
        )

    def _user(self, username, role):
        user = User.objects.create_user(
            username=username,
            email=f"{username}@example.com",
            password="test-password",
        )
        user.profile.organization = self.organization
        user.profile.role = role
        user.profile.save(update_fields=["organization", "role", "updated_at"])
        return user

    def test_resource_grant_allows_staff_to_read_request(self):
        self.client.force_login(self.staff)
        denied = self.client.get(f"/api/v1/requests/{self.request.pk}/")
        self.assertEqual(denied.status_code, 404)
        self.client.force_login(self.admin)
        created = self.client.post(
            "/api/v1/permissions/grants/",
            {
                "user_id": self.staff.pk,
                "resource_type": "REQUEST",
                "resource_id": self.request.pk,
                "permissions": ["read"],
            },
            content_type="application/json",
        )
        self.assertEqual(created.status_code, 201)
        self.client.force_login(self.staff)
        allowed = self.client.get(f"/api/v1/requests/{self.request.pk}/")
        self.assertEqual(allowed.status_code, 200)

    def test_delegated_admin_can_manage_resource_grants(self):
        self.client.force_login(self.admin)
        response = self.client.post(
            "/api/v1/permissions/delegated-admins/",
            {"delegate_id": self.staff.pk, "scopes": ["resources.manage"]},
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 201)
        self.client.force_login(self.staff)
        response = self.client.post(
            "/api/v1/permissions/grants/",
            {
                "user_id": self.staff.pk,
                "resource_type": "REQUEST",
                "resource_id": self.request.pk,
                "permissions": ["read"],
            },
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 201)
