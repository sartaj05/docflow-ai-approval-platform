from django.conf import settings
from django.core.mail import send_mail
from django.template.loader import render_to_string

from apps.notifications.models import NotificationPreference


CATEGORY_GENERAL = "general"
CATEGORY_WATCHED_REQUEST = "watched_request"
CATEGORY_COMMENT = "comment"
CATEGORY_APPROVAL = "approval"
CATEGORY_DOCUMENT = "document"
CATEGORY_AI = "ai"
CATEGORY_REMINDER = "reminder"
CATEGORY_CERTIFICATE = "certificate"
CATEGORY_DAILY_SUMMARY = "daily_summary"


def get_notification_preferences(user):
    preferences, created = NotificationPreference.objects.get_or_create(
        user=user,
    )

    return preferences


def is_in_app_allowed(user, category=CATEGORY_GENERAL):
    if not user or not user.is_authenticated:
        return False

    from apps.notifications.services.notification_routing import resolve_notification_channels

    return "in_app" in resolve_notification_channels(user, category)


def is_email_allowed(user, category=CATEGORY_GENERAL):
    if not user or not user.is_authenticated:
        return False

    if not getattr(settings, "ENABLE_EMAIL_NOTIFICATIONS", True):
        return False

    if not user.email:
        return False

    from apps.notifications.services.notification_routing import resolve_notification_channels

    return "email" in resolve_notification_channels(user, category)

def send_email_notification_if_allowed(
    user,
    category,
    subject,
    message,
    target_url="",
    notification=None,
    organization=None,
    notification_type="",
    metadata=None,
):
    from apps.notifications.models import (
        NotificationDeliveryChannel,
        NotificationDeliveryStatus,
    )
    from apps.notifications.services.delivery_service import (
        create_delivery_log,
        mark_delivery_skipped,
        send_email_with_delivery_log,
    )

    delivery_log = create_delivery_log(
        recipient=user,
        notification=notification,
        organization=organization,
        channel=NotificationDeliveryChannel.EMAIL,
        status=NotificationDeliveryStatus.PENDING,
        notification_type=notification_type,
        preference_category=category,
        subject=subject,
        message=message,
        target_url=target_url,
        metadata=metadata or {},
    )

    if not is_email_allowed(user, category):
        mark_delivery_skipped(
            delivery_log,
            reason="Email notification disabled by user preference or global setting.",
        )
        return False

    result_log = send_email_with_delivery_log(delivery_log)

    return result_log.status == NotificationDeliveryStatus.SENT
