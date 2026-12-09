from datetime import datetime, time
from zoneinfo import ZoneInfo

from django.test import TestCase
from django.utils import timezone

from apps.accounts.models import User, UserRole
from apps.notifications.models import NotificationPreference
from apps.notifications.services.notification_routing import (
    is_quiet_hours,
    resolve_notification_channels,
)
from apps.notifications.services.preference_service import CATEGORY_APPROVAL
from apps.organizations.models import Organization


class NotificationRoutingTests(TestCase):
    def setUp(self):
        organization = Organization.objects.create(name="Routing Org", email="routing@example.com")
        self.user = User.objects.create_user(
            username="routing-user",
            email="routing-user@example.com",
            password="password-123",
        )
        self.user.profile.organization = organization
        self.user.profile.role = UserRole.STAFF
        self.user.profile.save(update_fields=["organization", "role", "updated_at"])

    def test_quiet_hours_handle_overnight_window(self):
        NotificationPreference.objects.update_or_create(
            user=self.user,
            defaults={
                "quiet_hours_enabled": True,
                "quiet_hours_start": time(22, 0),
                "quiet_hours_end": time(7, 0),
                "quiet_hours_timezone": "UTC",
            },
        )
        during = timezone.make_aware(datetime(2026, 12, 9, 23, 30), ZoneInfo("UTC"))
        outside = timezone.make_aware(datetime(2026, 12, 9, 12, 0), ZoneInfo("UTC"))
        self.assertTrue(is_quiet_hours(self.user, during))
        self.assertFalse(is_quiet_hours(self.user, outside))
        self.assertEqual(resolve_notification_channels(self.user, CATEGORY_APPROVAL, during), ["in_app"])

    def test_routing_rules_choose_channels_and_api_exposes_them(self):
        NotificationPreference.objects.update_or_create(
            user=self.user,
            defaults={"routing_rules": {CATEGORY_APPROVAL: ["email"]}},
        )
        self.assertEqual(resolve_notification_channels(self.user, CATEGORY_APPROVAL), ["email"])
        self.client.force_login(self.user)
        response = self.client.get("/api/v1/notifications/routing/?category=approval")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["channels"], ["email"])

        updated = self.client.patch(
            "/api/v1/notifications/preferences/",
            {"quiet_hours_enabled": True, "quiet_hours_timezone": "UTC"},
            content_type="application/json",
        )
        self.assertEqual(updated.status_code, 200)
        self.assertTrue(updated.json()["quiet_hours_enabled"])
