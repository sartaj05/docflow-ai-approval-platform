from django.test import TestCase

from apps.accounts.models import SCIMToken, User, UserRole
from apps.organizations.models import Organization


class SCIMTokenTests(TestCase):
    def test_token_is_stored_as_hash_and_authenticates(self):
        organization = Organization.objects.create(name="Identity Org", email="identity@example.com")
        user = User.objects.create_user(
            username="identity-admin",
            email="identity-admin@example.com",
            password="test-password",
        )
        token, raw_token = SCIMToken.issue(
            organization=organization,
            name="Provisioning",
            created_by=user,
        )

        self.assertNotEqual(token.token_hash, raw_token)
        self.assertEqual(SCIMToken.authenticate(raw_token, organization.pk).pk, token.pk)


class UserAdminLifecycleTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Lifecycle Org",
            email="lifecycle@example.com",
        )
        self.admin = User.objects.create_user(
            username="lifecycle-admin",
            email="lifecycle-admin@example.com",
            password="Admin-password-42!",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        self.client.force_login(self.admin)

    def test_admin_can_create_update_deactivate_and_reset_user(self):
        created = self.client.post(
            "/api/v1/users/",
            data={
                "username": "managed-user",
                "email": "managed@example.com",
                "full_name": "Managed User",
                "role": UserRole.APPROVER,
                "password": "User-password-42!",
            },
            content_type="application/json",
        )

        self.assertEqual(created.status_code, 201)
        managed_id = created.json()["id"]
        self.assertEqual(created.json()["role"], UserRole.APPROVER)

        listed = self.client.get("/api/v1/users/")
        self.assertEqual(listed.status_code, 200)
        self.assertEqual(len(listed.json()), 2)

        updated = self.client.patch(
            f"/api/v1/users/{managed_id}/",
            data={"is_active": False},
            content_type="application/json",
        )
        self.assertEqual(updated.status_code, 200)
        self.assertFalse(updated.json()["is_active"])

        reset = self.client.post(
            f"/api/v1/users/{managed_id}/reset-password/",
            data={},
            content_type="application/json",
        )
        self.assertEqual(reset.status_code, 200)
        self.assertTrue(reset.json()["temporary_password"])
        self.assertTrue(User.objects.get(pk=managed_id).check_password(reset.json()["temporary_password"]))
