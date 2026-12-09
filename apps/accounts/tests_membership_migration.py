from django.test import TestCase

from apps.accounts.models import OrganizationMembership, User, UserRole
from apps.organizations.models import Organization


class OrganizationMembershipPersistenceTests(TestCase):
    def test_membership_model_supports_legacy_profile_workspace(self):
        organization = Organization.objects.create(name="Legacy Tenant", email="legacy-tenant@example.com")
        user = User.objects.create_user(
            username="legacy-tenant-user",
            email="legacy-tenant-user@example.com",
            password="password-123",
        )
        user.profile.organization = organization
        user.profile.role = UserRole.STAFF
        user.profile.save()
        membership = OrganizationMembership.objects.create(
            user=user,
            organization=organization,
            role=user.profile.role,
            is_default=True,
        )
        self.assertEqual(membership.organization_id, user.profile.organization_id)
