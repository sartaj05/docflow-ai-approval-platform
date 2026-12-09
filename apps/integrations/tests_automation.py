from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest, RequestPriority
from apps.integrations.models import AutomationExecution, AutomationRule, WebhookEvent
from apps.integrations.services.automation import emit_automation_event
from apps.notifications.models import Notification
from apps.organizations.models import Organization


class AutomationRuleTests(TestCase):
    def test_event_rule_runs_once_and_applies_actions_idempotently(self):
        organization = Organization.objects.create(name="Automation Org", email="automation@example.com")
        user = User.objects.create_user(
            username="automation-user",
            email="automation@example.com",
            password="password-123",
        )
        user.profile.organization = organization
        user.profile.role = UserRole.ORG_ADMIN
        user.profile.save()
        request = DocumentRequest.objects.create(
            organization=organization,
            created_by=user,
            title="Automation request",
            priority=RequestPriority.HIGH,
        )
        rule = AutomationRule.objects.create(
            organization=organization,
            name="Notify high priority",
            event_type=WebhookEvent.REQUEST_APPROVED,
            conditions={"field": "priority", "operator": "eq", "value": "HIGH"},
            actions=[{"type": "NOTIFY_CREATOR", "message": "Approved by automation"}],
            created_by=user,
        )
        first = emit_automation_event(
            document_request=request,
            event_type=WebhookEvent.REQUEST_APPROVED,
            event_key="request.approved:1:",
            payload={"id": request.pk},
        )
        second = emit_automation_event(
            document_request=request,
            event_type=WebhookEvent.REQUEST_APPROVED,
            event_key="request.approved:1:",
            payload={"id": request.pk},
        )
        self.assertEqual(first["executed"], 1)
        self.assertEqual(second["skipped"], 1)
        self.assertEqual(AutomationExecution.objects.filter(rule=rule).count(), 1)
        self.assertEqual(Notification.objects.filter(recipient=user).count(), 1)
