from django.conf import settings
from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.notifications.models import Notification, NotificationType, PushDevice
from apps.organizations.models import Organization


class ScheduledTaskConfigurationTests(TestCase):
    def test_sla_monitor_runs_every_five_minutes(self):
        schedule = settings.CELERY_BEAT_SCHEDULE["run-sla-monitor"]

        self.assertEqual(
            schedule["task"],
            "apps.notifications.tasks.run_sla_monitor_task",
        )
        self.assertEqual(schedule["schedule"].minute, set(range(0, 60, 5)))


class NotificationCenterTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Notifications Org",
            email="notifications@example.com",
        )
        self.user = User.objects.create_user(
            username="notification-admin",
            email="notification-admin@example.com",
            password="test-password",
        )
        self.user.profile.organization = self.organization
        self.user.profile.role = UserRole.ORG_ADMIN
        self.user.profile.save()

        Notification.objects.create(
            organization=self.organization,
            recipient=self.user,
            notification_type=NotificationType.REQUEST_ASSIGNED,
            title="Approval assigned",
            message="A new approval is waiting for you.",
        )
        Notification.objects.create(
            organization=self.organization,
            recipient=self.user,
            notification_type=NotificationType.REQUEST_APPROVED,
            title="Request approved",
            message="Your request was approved.",
            is_read=True,
        )

    def test_notification_center_filters_by_type_and_exposes_unread_count(self):
        self.client.force_login(self.user)

        response = self.client.get(
            "/notifications/?notification_type=REQUEST_ASSIGNED"
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.context["total_count"], 1)
        self.assertEqual(response.context["unread_count"], 1)

    def test_live_updates_endpoint_is_scoped_to_current_user(self):
        self.client.force_login(self.user)

        response = self.client.get("/api/v1/notifications/updates/")

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["unread_count"], 1)


class PushDeviceAPITests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Push Org",
            email="push@example.com",
        )
        self.user = User.objects.create_user(
            username="push-user",
            email="push-user@example.com",
            password="test-password",
        )
        self.user.profile.organization = self.organization
        self.user.profile.role = UserRole.STAFF
        self.user.profile.save()
        self.client.force_login(self.user)

    def test_register_list_and_deactivate_push_device(self):
        response = self.client.post(
            "/api/v1/notifications/push-devices/",
            data={"token": "fcm-token-1", "platform": "ANDROID"},
            content_type="application/json",
        )

        self.assertEqual(response.status_code, 201)
        self.assertTrue(PushDevice.objects.filter(token="fcm-token-1").exists())
        listed = self.client.get("/api/v1/notifications/push-devices/")
        self.assertEqual(listed.status_code, 200)
        self.assertEqual(listed.json()[0]["platform"], "ANDROID")

        removed = self.client.delete(
            "/api/v1/notifications/push-devices/",
            data={"token": "fcm-token-1"},
            content_type="application/json",
        )

        self.assertEqual(removed.status_code, 200)
        self.assertFalse(PushDevice.objects.get(token="fcm-token-1").is_active)
