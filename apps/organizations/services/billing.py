from calendar import monthrange

from django.db.models import F
from django.utils import timezone

from apps.organizations.models import OrganizationSubscription, UsageLedger


def current_period(day=None):
    day = day or timezone.localdate()
    return day.replace(day=1), day.replace(day=monthrange(day.year, day.month)[1])


def quota_for(organization, metric):
    subscription = OrganizationSubscription.objects.select_related("plan").filter(
        organization=organization,
        status__in=[
            OrganizationSubscription.Status.TRIALING,
            OrganizationSubscription.Status.ACTIVE,
        ],
    ).first()
    if not subscription:
        return None
    value = subscription.plan.quotas.get(metric)
    return int(value) if value is not None else None


def usage_for(organization, metric, day=None):
    start, _end = current_period(day)
    return UsageLedger.objects.filter(
        organization=organization,
        metric=metric,
        period_start=start,
    ).values_list("quantity", flat=True).first() or 0


def check_quota(organization, metric, increment=1):
    quota = quota_for(organization, metric)
    used = usage_for(organization, metric)
    return {
        "allowed": quota is None or used + increment <= quota,
        "metric": metric,
        "used": used,
        "quota": quota,
        "remaining": None if quota is None else max(0, quota - used),
    }


def record_usage(organization, metric, quantity=1, metadata=None, day=None):
    start, end = current_period(day)
    ledger, _created = UsageLedger.objects.get_or_create(
        organization=organization,
        metric=metric,
        period_start=start,
        defaults={"period_end": end, "metadata": metadata or {}},
    )
    UsageLedger.objects.filter(pk=ledger.pk).update(
        quantity=F("quantity") + quantity,
        period_end=end,
        metadata=metadata or ledger.metadata,
    )
    ledger.refresh_from_db()
    return ledger


def usage_summary(organization):
    start, end = current_period()
    rows = UsageLedger.objects.filter(
        organization=organization,
        period_start=start,
    ).order_by("metric")
    return {
        "period_start": start,
        "period_end": end,
        "metrics": [
            {
                "metric": row.metric,
                "used": row.quantity,
                "quota": quota_for(organization, row.metric),
            }
            for row in rows
        ],
    }
