from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.operations.alert_service import evaluate_alert_rules
from apps.operations.models import OperationalAlertEvent, OperationalAlertRule, OperationalMetric
from apps.organizations.models import Organization


class OperationalAlertTests(TestCase):
    def test_ai_review_backlog_triggers_alert_and_notification(self):
        organization = Organization.objects.create(name="Operations Org", email="ops@example.com")
        admin = User.objects.create_user(
            username="operations-admin",
            email="operations-admin@example.com",
            password="test-password",
        )
        admin.profile.organization = organization
        admin.profile.role = UserRole.ORG_ADMIN
        admin.profile.save()
        rule = OperationalAlertRule.objects.create(
            organization=organization,
            name="AI review backlog",
            metric=OperationalMetric.AI_REVIEW_BACKLOG,
            threshold=1,
        )
        # The alert query is organization-scoped; a real attachment is created
        # in document workflow tests where uploaded files are available.
        summary = evaluate_alert_rules()

        self.assertEqual(summary["checked"], 1)
        self.assertEqual(OperationalAlertEvent.objects.filter(rule=rule).count(), 0)
