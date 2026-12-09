from unittest.mock import Mock, patch

from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.integrations.models import (
    ChatNotificationChannel,
    ChatNotificationProvider,
)
from apps.integrations.services.chat_notifications import queue_chat_event, send_chat_notification
from apps.organizations.models import Organization


class ChatNotificationTests(TestCase):
    def setUp(self):
        organization = Organization.objects.create(name="Chat Org", email="chat@example.com")
        self.admin = User.objects.create_user(username="chat-admin", email="chat-admin@example.com", password="test-password")
        self.admin.profile.organization = organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])
        self.request = DocumentRequest.objects.create(organization=organization, title="Chat request")
        self.channel = ChatNotificationChannel.objects.create(
            organization=organization, created_by=self.admin, name="Slack",
            provider=ChatNotificationProvider.SLACK, webhook_url="https://hooks.slack.com/services/test",
        )

    @patch("apps.integrations.services.chat_notifications.validate_webhook_url")
    @patch("apps.integrations.services.chat_notifications.requests.post")
    def test_slack_delivery_uses_provider_payload(self, post, validate_url):
        validate_url.return_value = self.channel.get_webhook_url()
        post.return_value = Mock(status_code=200)
        delivery = queue_chat_event(self.request, "request.submitted", {"request_number": "REQ-1", "title": "Chat request"})[0]
        result = send_chat_notification(delivery)
        self.assertTrue(result["success"])
        self.assertEqual(post.call_args.kwargs["json"]["blocks"][0]["type"], "section")
        delivery.refresh_from_db()
        self.assertEqual(delivery.status, "SENT")

    def test_channel_configuration_is_scoped_to_organization_admin(self):
        self.client.force_login(self.admin)
        response = self.client.post(
            "/api/v1/integrations/chat/",
            {"name": "Teams", "provider": "TEAMS", "webhook_url": "https://outlook.office.com/webhook/test"},
            content_type="application/json",
        )
        self.assertEqual(response.status_code, 201)
        self.assertNotEqual(ChatNotificationChannel.objects.get(name="Teams").webhook_url, "https://outlook.office.com/webhook/test")
