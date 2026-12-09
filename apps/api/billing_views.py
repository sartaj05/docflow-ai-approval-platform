from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.organizations.models import OrganizationSubscription, SubscriptionPlan
from apps.organizations.services.billing import usage_summary


def _is_admin(user):
    return user.is_superuser or getattr(getattr(user, "profile", None), "role", "") == "ORG_ADMIN"


class BillingPlanView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        return Response([
            {
                "code": plan.code,
                "name": plan.name,
                "monthly_price": str(plan.monthly_price),
                "quotas": plan.quotas,
            }
            for plan in SubscriptionPlan.objects.filter(is_active=True)
        ])


class BillingSubscriptionView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        subscription = OrganizationSubscription.objects.select_related("plan").filter(
            organization=organization
        ).first()
        if not subscription:
            return Response({"subscription": None, "usage": usage_summary(organization)})
        return Response({
            "subscription": {
                "id": subscription.pk,
                "plan": subscription.plan.code,
                "status": subscription.status,
                "renewal_at": subscription.renewal_at,
                "external_customer_id": subscription.external_customer_id,
            },
            "usage": usage_summary(subscription.organization),
        })

    def post(self, request):
        if not _is_admin(request.user):
            return Response({"detail": "Only organization admins can manage billing."}, status=403)
        organization = get_user_organization(request.user)
        plan = SubscriptionPlan.objects.filter(
            code=request.data.get("plan_code"),
            is_active=True,
        ).first()
        if not plan:
            return Response({"detail": "Active subscription plan not found."}, status=404)
        subscription, created = OrganizationSubscription.objects.update_or_create(
            organization=organization,
            defaults={
                "plan": plan,
                "status": request.data.get("status", OrganizationSubscription.Status.ACTIVE),
                "external_customer_id": request.data.get("external_customer_id", ""),
            },
        )
        return Response({
            "id": subscription.pk,
            "plan": subscription.plan.code,
            "status": subscription.status,
        }, status=201 if created else 200)


class BillingUsageView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        return Response(usage_summary(get_user_organization(request.user)))
