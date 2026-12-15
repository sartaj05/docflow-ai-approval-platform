from django.db import transaction
from django.utils import timezone

from apps.notifications.models import EmailSuppression, NotificationDeliveryLog
from apps.notifications.services.delivery_service import mark_delivery_bounced


SUPPORTED_EVENTS = {"bounce", "complaint"}


@transaction.atomic
def process_email_event(*, event_type, email, reason="", provider_message_id="", metadata=None):
    event_type = str(event_type or "").strip().lower()
    email = str(email or "").strip().lower()
    if event_type not in SUPPORTED_EVENTS:
        raise ValueError("event_type must be bounce or complaint.")
    if not email:
        raise ValueError("email is required.")

    suppression, _created = EmailSuppression.objects.update_or_create(
        email=email,
        defaults={
            "reason": (
                EmailSuppression.Reason.COMPLAINT
                if event_type == "complaint"
                else EmailSuppression.Reason.BOUNCE
            ),
            "details": metadata or {},
            "released_at": None,
        },
    )
    deliveries = NotificationDeliveryLog.objects.filter(
        recipient_email__iexact=email,
        status__in=["PENDING", "RETRYING", "FAILED", "SENT"],
    )
    updated = 0
    for delivery in deliveries.select_for_update():
        mark_delivery_bounced(
            delivery,
            reason=reason or f"Email provider reported a {event_type}.",
            complaint=event_type == "complaint",
            provider_message_id=provider_message_id,
        )
        updated += 1

    return {
        "email": email,
        "event_type": event_type,
        "suppression_id": suppression.pk,
        "deliveries_updated": updated,
        "processed_at": timezone.now(),
    }
