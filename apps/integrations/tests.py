from unittest.mock import Mock, patch

from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest, RequestStatus
from apps.integrations.models import (
    WebhookDelivery,
    WebhookDeliveryStatus,
    WebhookEndpoint,
    WebhookEvent,
)
from apps.integrations.crypto import ENCRYPTED_SECRET_PREFIX
from apps.integrations.services.webhook_service import (
    build_webhook_payload,
    queue_webhook_event,
    validate_webhook_url,
)
from apps.integrations.tasks import deliver_webhook_task
from apps.organizations.models import Organization


class WebhookDeliveryTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Webhook Org",
            email="webhooks@example.com",
        )
        self.admin = User.objects.create_user(
            username="webhook-admin",
            email="webhook-admin@example.com",
            password="Webhook-password-42!",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        self.document_request = DocumentRequest.objects.create(
            organization=self.organization,
            title="Webhook request",
            status=RequestStatus.SUBMITTED,
        )
        self.endpoint = WebhookEndpoint.objects.create(
            organization=self.organization,
            name="ERP",
            url="https://example.com/docflow-hook",
            secret="test-secret",
            events=[WebhookEvent.REQUEST_SUBMITTED],
        )

    def test_endpoint_secret_is_encrypted_at_rest(self):
        self.assertTrue(self.endpoint.secret.startswith(ENCRYPTED_SECRET_PREFIX))
        self.assertEqual(self.endpoint.get_decrypted_secret(), "test-secret")

    def test_event_is_queued_only_for_subscribed_endpoint(self):
        deliveries = queue_webhook_event(
            self.document_request,
            WebhookEvent.REQUEST_SUBMITTED,
        )

        self.assertEqual(len(deliveries), 1)
        self.assertEqual(deliveries[0].event_type, WebhookEvent.REQUEST_SUBMITTED)
        self.assertEqual(
            build_webhook_payload(
                self.document_request,
                WebhookEvent.REQUEST_SUBMITTED,
            )["request_number"],
            self.document_request.request_number,
        )

        duplicate = queue_webhook_event(
            self.document_request,
            WebhookEvent.REQUEST_SUBMITTED,
        )
        self.assertEqual(len(duplicate), 1)
        self.assertEqual(duplicate[0].pk, deliveries[0].pk)
        self.assertEqual(WebhookDelivery.objects.count(), 1)

    @patch("apps.integrations.tasks.requests.post")
    @patch("apps.integrations.tasks.validate_webhook_url")
    def test_delivery_is_signed_and_marked_sent(self, validate_url, post):
        post.return_value = Mock(status_code=200, text="ok")
        delivery = queue_webhook_event(
            self.document_request,
            WebhookEvent.REQUEST_SUBMITTED,
        )[0]

        result = deliver_webhook_task.run(delivery.pk)
        delivery.refresh_from_db()

        self.assertTrue(result["success"])
        self.assertEqual(delivery.status, WebhookDeliveryStatus.SENT)
        validate_url.assert_called_once_with(self.endpoint.url, resolve=True)
        headers = post.call_args.kwargs["headers"]
        self.assertTrue(headers["X-DocFlow-Signature"].startswith("sha256="))
        self.assertEqual(headers["X-DocFlow-Idempotency-Key"], delivery.idempotency_key)
        self.assertFalse(post.call_args.kwargs["allow_redirects"])

    def test_admin_can_list_and_replay_a_delivery(self):
        delivery = WebhookDelivery.objects.create(
            endpoint=self.endpoint,
            event_type=WebhookEvent.REQUEST_SUBMITTED,
            payload={"request_number": self.document_request.request_number},
        )
        self.client.force_login(self.admin)

        listed = self.client.get("/api/v1/webhooks/deliveries/")
        self.assertEqual(listed.status_code, 200)
        self.assertEqual(listed.json()[0]["idempotency_key"], str(delivery.idempotency_key))

        with self.captureOnCommitCallbacks(execute=True):
            with patch("apps.api.webhook_views._schedule_delivery") as schedule:
                replayed = self.client.post(
                    f"/api/v1/webhooks/deliveries/{delivery.pk}/replay/",
                    data={},
                    content_type="application/json",
                )
        self.assertEqual(replayed.status_code, 201)
        self.assertEqual(replayed.json()["replayed_from"], delivery.pk)
        schedule.assert_called_once()

    def test_private_webhook_destination_is_rejected_before_delivery(self):
        endpoint = WebhookEndpoint.objects.create(
            organization=self.organization,
            name="Internal ERP",
            url="http://127.0.0.1:8080/hook",
            secret="test-secret",
            events=[WebhookEvent.REQUEST_SUBMITTED],
        )

        with self.assertRaises(ValueError):
            validate_webhook_url(endpoint.url)

        delivery = WebhookDelivery.objects.create(
            endpoint=endpoint,
            event_type=WebhookEvent.REQUEST_SUBMITTED,
            payload={"request_number": self.document_request.request_number},
        )
        with patch("apps.integrations.tasks.requests.post") as post:
            result = deliver_webhook_task.run(delivery.pk)

        delivery.refresh_from_db()
        self.assertFalse(result["success"])
        self.assertEqual(delivery.status, WebhookDeliveryStatus.FAILED)
        post.assert_not_called()

    def test_cancelled_event_is_distinct_from_submitted(self):
        endpoint = WebhookEndpoint.objects.create(
            organization=self.organization,
            name="Cancellation ERP",
            url="https://example.com/cancellation-hook",
            secret="test-secret",
            events=[WebhookEvent.REQUEST_CANCELLED],
        )

        deliveries = queue_webhook_event(
            self.document_request,
            WebhookEvent.REQUEST_CANCELLED,
        )

        self.assertEqual(len(deliveries), 1)
        self.assertEqual(deliveries[0].endpoint_id, endpoint.id)
        self.assertEqual(deliveries[0].event_type, WebhookEvent.REQUEST_CANCELLED)
