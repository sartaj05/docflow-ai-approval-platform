import hashlib
import hmac
import json
from unittest.mock import patch

from django.conf import settings
from django.test import TestCase
from django.test import override_settings

from apps.accounts.models import User, UserRole
from apps.notifications.models import (
    EmailSuppression,
    Notification,
    NotificationDeliveryLog,
    NotificationDeliveryStatus,
    NotificationType,
    PushDevice,
)
from apps.notifications.services.delivery_service import (
    create_delivery_log,
    send_email_with_delivery_log,
)
from apps.notifications.services.email_events import process_email_event
from apps.notifications.tasks import retry_failed_notification_deliveries_task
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


class NotificationBounceAndRetryTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Delivery Events Org",
            email="delivery-events@example.com",
        )
        self.user = User.objects.create_user(
            username="delivery-events-user",
            email="delivery-events@example.com",
            password="test-password",
        )
        self.user.profile.organization = self.organization
        self.user.profile.role = UserRole.ORG_ADMIN
        self.user.profile.save()

    def test_bounce_suppresses_future_delivery(self):
        delivery = create_delivery_log(
            recipient=self.user,
            organization=self.organization,
            subject="Approval update",
            message="An approval needs your attention.",
        )

        result = process_email_event(
            event_type="bounce",
            email=self.user.email,
            reason="Mailbox does not exist",
            provider_message_id="provider-123",
        )

        delivery.refresh_from_db()
        self.assertEqual(delivery.status, NotificationDeliveryStatus.BOUNCED)
        self.assertEqual(delivery.provider_message_id, "provider-123")
        self.assertEqual(result["deliveries_updated"], 1)
        self.assertTrue(EmailSuppression.objects.filter(email=self.user.email).exists())

        future_delivery = create_delivery_log(
            recipient=self.user,
            organization=self.organization,
            subject="Another update",
            message="This should be skipped.",
        )
        with patch("apps.notifications.services.delivery_service.send_mail") as send_mail:
            result_log = send_email_with_delivery_log(future_delivery)

        self.assertEqual(result_log.status, NotificationDeliveryStatus.SKIPPED)
        send_mail.assert_not_called()

    @override_settings(EMAIL_BOUNCE_WEBHOOK_SECRET="test-webhook-secret")
    def test_signed_email_event_webhook_updates_delivery(self):
        delivery = create_delivery_log(
            recipient=self.user,
            organization=self.organization,
            subject="Webhook delivery",
            message="Webhook event",
        )
        payload = json.dumps(
            {
                "event_type": "complaint",
                "email": self.user.email,
                "reason": "User marked message as spam",
                "provider_message_id": "provider-complaint-1",
            }
        ).encode("utf-8")
        signature = hmac.new(
            b"test-webhook-secret",
            payload,
            hashlib.sha256,
        ).hexdigest()

        response = self.client.post(
            "/api/v1/webhooks/email-events/",
            data=payload,
            content_type="application/json",
            HTTP_X_DOCFLOW_WEBHOOK_SIGNATURE=signature,
        )

        self.assertEqual(response.status_code, 200)
        delivery.refresh_from_db()
        self.assertEqual(delivery.status, NotificationDeliveryStatus.COMPLAINT)

    @patch("apps.notifications.services.delivery_service.send_mail")
    def test_failed_delivery_is_retried_by_scheduled_task(self, send_mail):
        send_mail.return_value = 1
        delivery = NotificationDeliveryLog.objects.create(
            recipient=self.user,
            organization=self.organization,
            channel="EMAIL",
            status=NotificationDeliveryStatus.FAILED,
            subject="Retry me",
            message="Retry message",
            recipient_email=self.user.email,
            from_email="noreply@example.com",
            retry_count=0,
        )

        result = retry_failed_notification_deliveries_task.run()

        delivery.refresh_from_db()
        self.assertEqual(result["processed"], 1)
        self.assertEqual(delivery.status, NotificationDeliveryStatus.SENT)
