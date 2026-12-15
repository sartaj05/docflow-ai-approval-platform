from unittest.mock import patch

from django.test import TestCase
from django.urls import reverse

from apps.accounts.models import (
    EmailVerificationToken,
    OrganizationInvitation,
    OrganizationMembership,
    SCIMToken,
    User,
    UserRole,
)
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


class EmailVerificationAndInvitationTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Invitation Org",
            email="invitation@example.com",
        )
        self.admin = User.objects.create_user(
            username="invitation-admin",
            email="invitation-admin@example.com",
            password="Admin-password-42!",
            is_email_verified=True,
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])

    def test_email_verification_token_is_single_use(self):
        user = User.objects.create_user(
            username="verification-user",
            email="verification@example.com",
            password="User-password-42!",
        )
        _token, raw_token = EmailVerificationToken.issue(user)

        response = self.client.get(
            reverse("accounts:verify_email", args=[raw_token])
        )

        self.assertEqual(response.status_code, 200)
        user.refresh_from_db()
        self.assertTrue(user.is_email_verified)
        self.assertEqual(
            self.client.get(reverse("accounts:verify_email", args=[raw_token])).status_code,
            400,
        )

    @patch("apps.accounts.email_service._send_html_email")
    def test_org_admin_can_issue_invitation(self, send_email):
        self.client.force_login(self.admin)

        response = self.client.post(
            "/api/v1/invitations/",
            {"email": "new-member@example.com", "role": UserRole.APPROVER},
            content_type="application/json",
        )

        self.assertEqual(response.status_code, 201)
        invitation = OrganizationInvitation.objects.get(email="new-member@example.com")
        self.assertEqual(invitation.role, UserRole.APPROVER)
        send_email.assert_called_once()

    def test_invitation_acceptance_creates_verified_member(self):
        invitation, raw_token = OrganizationInvitation.issue(
            organization=self.organization,
            email="new-member@example.com",
            role=UserRole.APPROVER,
            invited_by=self.admin,
        )

        response = self.client.post(
            reverse("accounts:accept_invitation", args=[raw_token]),
            {
                "full_name": "New Member",
                "username": "new-member",
                "password1": "Member-password-42!",
                "password2": "Member-password-42!",
            },
        )

        self.assertEqual(response.status_code, 302)
        user = User.objects.get(email="new-member@example.com")
        self.assertTrue(user.is_email_verified)
        self.assertEqual(user.profile.organization_id, self.organization.pk)
        self.assertEqual(user.profile.role, UserRole.APPROVER)
        self.assertTrue(
            OrganizationMembership.objects.filter(
                user=user,
                organization=self.organization,
                role=UserRole.APPROVER,
                is_active=True,
            ).exists()
        )
        invitation.refresh_from_db()
        self.assertEqual(invitation.accepted_user_id, user.pk)
        self.assertIsNotNone(invitation.accepted_at)
