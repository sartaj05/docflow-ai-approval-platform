from django.db.models import Q
from django.utils import timezone

from apps.accounts.models import AccessPolicy


def _condition_matches(conditions, context):
    if not conditions:
        return True
    if "all" in conditions:
        return all(_condition_matches(item, context) for item in conditions["all"])
    if "any" in conditions:
        return any(_condition_matches(item, context) for item in conditions["any"])
    field = conditions.get("field")
    if not field:
        return False
    actual = context.get(field)
    expected = conditions.get("value")
    operator = str(conditions.get("operator", "eq")).lower()
    if operator == "exists":
        return actual is not None
    if actual is None:
        return False
    if operator == "in":
        return actual in (expected if isinstance(expected, list) else [expected])
    if operator == "contains":
        return str(expected).casefold() in str(actual).casefold()
    if operator == "neq":
        return actual != expected
    if operator in {"gt", "gte", "lt", "lte"}:
        try:
            left, right = float(actual), float(expected)
        except (TypeError, ValueError):
            return False
        return {
            "gt": left > right,
            "gte": left >= right,
            "lt": left < right,
            "lte": left <= right,
        }[operator]
    return actual == expected


def evaluate_access_policy(*, user, organization, resource_type, action, context=None):
    if not user or not organization:
        return False
    if user.is_superuser:
        return True
    now = timezone.now()
    policies = AccessPolicy.objects.filter(
        organization=organization,
        resource_type=resource_type,
        action=action,
        is_active=True,
    ).filter(
        Q(starts_at__isnull=True) | Q(starts_at__lte=now),
    ).filter(
        Q(expires_at__isnull=True) | Q(expires_at__gt=now),
    )
    profile = getattr(user, "profile", None)
    matched = []
    for policy in policies:
        if policy.role and (not profile or profile.role != policy.role):
            continue
        if _condition_matches(policy.conditions, context or {}):
            matched.append(policy)
    if not matched:
        return True
    if any(policy.effect == AccessPolicy.Effect.DENY for policy in matched):
        return False
    return True
