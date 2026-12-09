from django.test import TestCase

from apps.approvals.models import DocumentRequest
from apps.organizations.models import Organization, OrganizationSubscription, SubscriptionPlan
from apps.organizations.services.billing import check_quota, record_usage


class BillingQuotaTests(TestCase):
    def test_usage_metering_blocks_requests_after_plan_quota(self):
        organization = Organization.objects.create(name="Billing Org", email="billing@example.com")
        plan = SubscriptionPlan.objects.create(
            code="starter",
            name="Starter",
            quotas={"approval_requests": 2},
        )
        OrganizationSubscription.objects.create(
            organization=organization,
            plan=plan,
            status=OrganizationSubscription.Status.ACTIVE,
        )
        self.assertTrue(check_quota(organization, "approval_requests")["allowed"])
        record_usage(organization, "approval_requests")
        record_usage(organization, "approval_requests")
        result = check_quota(organization, "approval_requests")
        self.assertFalse(result["allowed"])
        self.assertEqual(result["used"], 2)

    def test_existing_requests_without_subscription_remain_unlimited(self):
        organization = Organization.objects.create(name="Legacy Billing Org", email="legacy-billing@example.com")
        self.assertTrue(check_quota(organization, "approval_requests")["allowed"])
        DocumentRequest.objects.create(organization=organization, title="Legacy request")
