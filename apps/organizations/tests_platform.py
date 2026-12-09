from django.test import TestCase
from rest_framework.test import APIRequestFactory

from apps.accounts.models import User, UserRole
from apps.api.throttles import TenantRateThrottle
from apps.organizations.models import OrganizationPlatformSettings
from apps.organizations.services.platform_settings import is_feature_enabled
from apps.organizations.models import Organization


class PlatformSettingsTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(name="Platform Org", email="platform@example.com")
        self.admin = self._user("platform-admin", UserRole.ORG_ADMIN)
        self.staff = self._user("platform-staff", UserRole.STAFF)

    def _user(self, username, role):
        user = User.objects.create_user(
            username=username,
            email=f"{username}@example.com",
            password="password-123",
        )
        user.profile.organization = self.organization
        user.profile.role = role
        user.profile.save(update_fields=["organization", "role", "updated_at"])
        return user

    def test_feature_flags_and_tenant_settings_api(self):
        self.client.force_login(self.admin)
        flag = self.client.post(
            "/api/v1/platform/feature-flags/",
            {"key": "semantic-search", "enabled": True, "config": {"provider": "local"}},
            content_type="application/json",
        )
        self.assertEqual(flag.status_code, 201)
        self.assertTrue(is_feature_enabled(self.organization, "semantic-search"))
        settings_response = self.client.patch(
            "/api/v1/platform/settings/",
            {
                "maintenance_enabled": True,
                "maintenance_message": "Platform upgrade in progress.",
                "api_rate_limit_per_minute": 5,
            },
            content_type="application/json",
        )
        self.assertEqual(settings_response.status_code, 200)
        self.assertEqual(settings_response.json()["api_rate_limit_per_minute"], 5)

    def test_tenant_maintenance_blocks_staff_but_not_org_admin(self):
        OrganizationPlatformSettings.objects.create(
            organization=self.organization,
            maintenance_enabled=True,
            maintenance_message="Tenant maintenance",
        )
        self.client.force_login(self.staff)
        blocked = self.client.get("/api/v1/requests/")
        self.assertEqual(blocked.status_code, 503)
        self.assertTrue(blocked.json()["organization_maintenance"])
        self.client.force_login(self.admin)
        allowed = self.client.get("/api/v1/requests/")
        self.assertNotEqual(allowed.status_code, 503)

    def test_tenant_throttle_reads_organization_rate(self):
        OrganizationPlatformSettings.objects.create(
            organization=self.organization,
            api_rate_limit_per_minute=7,
        )
        request = APIRequestFactory().get("/api/v1/requests/")
        request.user = self.staff
        throttle = TenantRateThrottle()
        self.assertIn(f"tenant-{self.organization.pk}", throttle.get_cache_key(request, None))
        self.assertEqual(throttle.get_rate(), "7/minute")
