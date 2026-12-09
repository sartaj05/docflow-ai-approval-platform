from django.test import TestCase

from apps.accounts.models import OrganizationMembership, User, UserRole
from apps.organizations.models import Organization


class OrganizationMembershipTests(TestCase):
    def setUp(self):
        self.first = Organization.objects.create(name="First tenant", email="first@example.com")
        self.second = Organization.objects.create(name="Second tenant", email="second@example.com")
        self.user = User.objects.create_user(
            username="multi-tenant-user",
            email="multi@example.com",
            password="password-123",
        )
        self.user.profile.organization = self.first
        self.user.profile.role = UserRole.ORG_ADMIN
        self.user.profile.save(update_fields=["organization", "role", "updated_at"])
        OrganizationMembership.objects.create(
            user=self.user,
            organization=self.first,
            role=UserRole.ORG_ADMIN,
            is_default=True,
        )
        OrganizationMembership.objects.create(
            user=self.user,
            organization=self.second,
            role=UserRole.APPROVER,
        )
        self.client.force_login(self.user)

    def test_user_can_list_and_switch_only_to_membership_tenant(self):
        response = self.client.get("/api/v1/organizations/memberships/")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(len(response.json()["memberships"]), 2)

        switched = self.client.post(
            "/api/v1/organizations/memberships/",
            data={"organization_id": self.second.pk},
            content_type="application/json",
        )
        self.assertEqual(switched.status_code, 200)
        self.assertEqual(switched.json()["active_organization_id"], self.second.pk)

        denied = self.client.post(
            "/api/v1/organizations/memberships/",
            data={"organization_id": 999999},
            content_type="application/json",
        )
        self.assertEqual(denied.status_code, 403)
