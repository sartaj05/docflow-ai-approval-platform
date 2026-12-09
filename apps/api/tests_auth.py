from django.test import TestCase

from apps.accounts.models import AuthRefreshToken, User, UserRole
from apps.organizations.models import Organization


class RefreshTokenFlowTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Auth Org",
            email="auth@example.com",
        )
        self.user = User.objects.create_user(
            username="auth-user",
            email="auth-user@example.com",
            password="Auth-password-42!",
        )
        self.user.profile.organization = self.organization
        self.user.profile.role = UserRole.STAFF
        self.user.profile.save(update_fields=["organization", "role", "updated_at"])

    def test_issue_refresh_rotate_and_logout_all(self):
        self.client.force_login(self.user)
        issued = self.client.post("/api/v1/auth/token/")

        self.assertEqual(issued.status_code, 201)
        payload = issued.json()
        self.assertTrue(payload["token"])
        self.assertTrue(payload["refresh_token"])
        self.assertEqual(AuthRefreshToken.objects.filter(user=self.user).count(), 1)

        rotated = self.client.post(
            "/api/v1/auth/token/refresh/",
            data={"refresh_token": payload["refresh_token"]},
            content_type="application/json",
        )
        self.assertEqual(rotated.status_code, 200)
        self.assertNotEqual(rotated.json()["refresh_token"], payload["refresh_token"])
        self.assertEqual(
            AuthRefreshToken.objects.filter(user=self.user, revoked_at__isnull=True).count(),
            1,
        )

        logout = self.client.post(
            "/api/v1/auth/logout-all/",
            HTTP_AUTHORIZATION=f"Token {rotated.json()['token']}",
        )
        self.assertEqual(logout.status_code, 200)
        self.assertEqual(logout.json()["refresh_tokens_revoked"], 1)

        rejected = self.client.post(
            "/api/v1/auth/token/refresh/",
            data={"refresh_token": rotated.json()["refresh_token"]},
            content_type="application/json",
        )
        self.assertEqual(rejected.status_code, 401)
