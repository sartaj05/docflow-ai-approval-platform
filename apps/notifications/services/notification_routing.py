from zoneinfo import ZoneInfo

from django.utils import timezone

from apps.notifications.services.preference_service import (
    CATEGORY_AI,
    CATEGORY_APPROVAL,
    CATEGORY_CERTIFICATE,
    CATEGORY_COMMENT,
    CATEGORY_DAILY_SUMMARY,
    CATEGORY_DOCUMENT,
    CATEGORY_GENERAL,
    CATEGORY_REMINDER,
    CATEGORY_WATCHED_REQUEST,
    get_notification_preferences,
)


CHANNEL_IN_APP = "in_app"
CHANNEL_EMAIL = "email"
VALID_CHANNELS = {CHANNEL_IN_APP, CHANNEL_EMAIL}


def _category_enabled(preferences, category, channel):
    if channel == CHANNEL_IN_APP and not preferences.in_app_enabled:
        return False
    if channel == CHANNEL_EMAIL and not preferences.email_enabled:
        return False
    suffix = "in_app" if channel == CHANNEL_IN_APP else "email"
    field = {
        CATEGORY_WATCHED_REQUEST: f"watched_request_{suffix}",
        CATEGORY_COMMENT: f"comments_{suffix}",
        CATEGORY_APPROVAL: f"approvals_{suffix}",
        CATEGORY_DOCUMENT: f"documents_{suffix}",
        CATEGORY_AI: f"ai_{suffix}",
        CATEGORY_REMINDER: f"reminders_{suffix}",
        CATEGORY_CERTIFICATE: f"certificates_{suffix}",
        CATEGORY_DAILY_SUMMARY: "daily_summary_email",
    }.get(category)
    return bool(getattr(preferences, field, True)) if field else True


def is_quiet_hours(user, now=None):
    preferences = get_notification_preferences(user)
    if not preferences.quiet_hours_enabled:
        return False
    start = preferences.quiet_hours_start
    end = preferences.quiet_hours_end
    if not start or not end or start == end:
        return False
    try:
        local_now = timezone.localtime(
            now or timezone.now(),
            ZoneInfo(preferences.quiet_hours_timezone),
        )
    except (KeyError, ValueError):
        local_now = timezone.localtime(now or timezone.now())
    current = local_now.timetz().replace(tzinfo=None)
    if start < end:
        return start <= current < end
    return current >= start or current < end


def resolve_notification_channels(user, category=CATEGORY_GENERAL, now=None):
    preferences = get_notification_preferences(user)
    channels = {
        channel
        for channel in (CHANNEL_IN_APP, CHANNEL_EMAIL)
        if _category_enabled(preferences, category, channel)
    }
    rules = preferences.routing_rules or {}
    configured = rules.get(category) or rules.get("default")
    if isinstance(configured, list):
        channels &= {str(channel).lower() for channel in configured} & VALID_CHANNELS
    if is_quiet_hours(user, now=now):
        channels.discard(CHANNEL_EMAIL)
    return sorted(channels)
