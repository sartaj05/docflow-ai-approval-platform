from datetime import timedelta

from django.test import TestCase
from django.utils import timezone

from apps.accounts.models import AccessPolicy, User, UserRole
from apps.accounts.services.policy_access import evaluate_access_policy
from apps.organizations.models import Organization


class PolicyAccessTests(TestCase):
    def test_active_deny_policy_blocks_matching_role_and_condition(self):
        organization = Organization.objects.create(name="Policy Org", email="policy@example.com")
        user = User.objects.create_user(
            username="policy-approver",
            email="policy-approver@example.com",
            password="password-123",
        )
        user.profile.organization = organization
        user.profile.role = UserRole.APPROVER
        user.profile.save()
        AccessPolicy.objects.create(
            organization=organization,
            name="Block urgent writes",
            resource_type=AccessPolicy.ResourceType.REQUEST,
            action="write",
            effect=AccessPolicy.Effect.DENY,
            role=UserRole.APPROVER,
            conditions={"field": "priority", "operator": "eq", "value": "URGENT"},
            expires_at=timezone.now() + timedelta(hours=1),
            created_by=user,
        )
        self.assertFalse(evaluate_access_policy(
            user=user,
            organization=organization,
            resource_type="REQUEST",
            action="write",
            context={"priority": "URGENT"},
        ))
        self.assertTrue(evaluate_access_policy(
            user=user,
            organization=organization,
            resource_type="REQUEST",
            action="write",
            context={"priority": "LOW"},
        ))
