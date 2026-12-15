from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.accounts.services.role_permissions import has_role_permission
from apps.organizations.models import Organization


class RolePermissionMatrixTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Role Matrix Org",
            email="role-matrix@example.com",
        )
        self.admin = User.objects.create_user(
            username="role-admin",
            email="role-admin@example.com",
            password="Admin-password-42!",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        self.staff = User.objects.create_user(
            username="role-staff",
            email="role-staff@example.com",
            password="Staff-password-42!",
        )
        self.staff.profile.organization = self.organization
        self.staff.profile.role = UserRole.STAFF
        self.staff.profile.save(update_fields=["organization", "role", "updated_at"])

    def test_admin_and_staff_receive_different_management_permissions(self):
        self.assertTrue(
            has_role_permission(self.admin, "invitations.manage", self.organization)
        )
        self.assertTrue(
            has_role_permission(self.admin, "billing.manage", self.organization)
        )
        self.assertFalse(
            has_role_permission(self.staff, "invitations.manage", self.organization)
        )
        self.assertTrue(
            has_role_permission(self.staff, "requests.write", self.organization)
        )

    def test_permission_is_denied_for_another_organization(self):
        other = Organization.objects.create(
            name="Other Role Org",
            email="other-role@example.com",
        )
        self.assertFalse(
            has_role_permission(self.admin, "billing.manage", other)
        )
