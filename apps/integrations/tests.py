from unittest.mock import Mock, patch

from django.test import TestCase

from apps.approvals.models import DocumentRequest, RequestStatus
from apps.integrations.models import (
    WebhookDeliveryStatus,
    WebhookEndpoint,
    WebhookEvent,
)
from apps.integrations.crypto import ENCRYPTED_SECRET_PREFIX
from apps.integrations.services.webhook_service import (
    build_webhook_payload,
    queue_webhook_event,
)
from apps.integrations.tasks import deliver_webhook_task
from apps.organizations.models import Organization


class WebhookDeliveryTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Webhook Org",
            email="webhooks@example.com",
        )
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

    @patch("apps.integrations.tasks.requests.post")
    def test_delivery_is_signed_and_marked_sent(self, post):
        post.return_value = Mock(status_code=200, text="ok")
        delivery = queue_webhook_event(
            self.document_request,
            WebhookEvent.REQUEST_SUBMITTED,
        )[0]

        result = deliver_webhook_task.run(delivery.pk)
        delivery.refresh_from_db()

        self.assertTrue(result["success"])
        self.assertEqual(delivery.status, WebhookDeliveryStatus.SENT)
        headers = post.call_args.kwargs["headers"]
        self.assertTrue(headers["X-DocFlow-Signature"].startswith("sha256="))
