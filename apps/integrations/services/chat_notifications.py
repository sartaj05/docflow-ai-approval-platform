import logging
from functools import partial

import requests
from django.db import transaction
from django.utils import timezone

from apps.integrations.models import (
    ChatNotificationChannel,
    ChatNotificationDelivery,
    ChatNotificationDeliveryStatus,
    ChatNotificationProvider,
)
from apps.integrations.services.webhook_service import validate_webhook_url

logger = logging.getLogger(__name__)


def build_chat_payload(channel, event_type, payload):
    title = f"DocFlow: {event_type}"
    request_number = payload.get("request_number", payload.get("id", ""))
    text = f"{title} — {request_number}: {payload.get('title', '')}"
    if channel.provider == ChatNotificationProvider.SLACK:
        return {"text": text, "blocks": [{"type": "section", "text": {"type": "mrkdwn", "text": text}}]}
    return {
        "@type": "MessageCard",
        "@context": "https://schema.org/extensions",
        "summary": title,
        "themeColor": "2563EB",
        "sections": [{"activityTitle": text, "facts": [{"name": "Status", "value": str(payload.get("status", ""))}]}],
    }


def _schedule_delivery(delivery_id):
    from apps.integrations.tasks import deliver_chat_notification_task
    try:
        deliver_chat_notification_task.delay(delivery_id)
    except Exception as exc:
        logger.exception("Unable to queue chat notification %s", delivery_id)
        ChatNotificationDelivery.objects.filter(pk=delivery_id).update(status=ChatNotificationDeliveryStatus.FAILED, error_message=str(exc))


def queue_chat_event(document_request, event_type, payload):
    channels = ChatNotificationChannel.objects.filter(organization_id=document_request.organization_id, is_active=True)
    queued = []
    for channel in channels:
        if not channel.subscribes_to(event_type):
            continue
        key = f"chat:{channel.pk}:{document_request.pk}:{event_type}"
        delivery, created = ChatNotificationDelivery.objects.get_or_create(
            idempotency_key=key,
            defaults={"channel": channel, "event_type": event_type, "payload": build_chat_payload(channel, event_type, payload)},
        )
        if created:
            transaction.on_commit(partial(_schedule_delivery, delivery.pk))
        queued.append(delivery)
    return queued


def send_chat_notification(delivery):
    if not delivery.channel or not delivery.channel.is_active:
        delivery.status = ChatNotificationDeliveryStatus.FAILED
        delivery.error_message = "Chat channel is inactive or deleted."
        delivery.save(update_fields=["status", "error_message"])
        return {"success": False, "error": delivery.error_message}
    try:
        url = validate_webhook_url(delivery.channel.get_webhook_url(), resolve=True)
        response = requests.post(str(url), json=delivery.payload, timeout=10, allow_redirects=False)
        delivery.response_status = response.status_code
        if not 200 <= response.status_code < 300:
            raise RuntimeError(f"Chat provider returned HTTP {response.status_code}.")
        now = timezone.now()
        delivery.status = ChatNotificationDeliveryStatus.SENT
        delivery.delivered_at = now
        delivery.error_message = ""
        delivery.save(update_fields=["response_status", "status", "delivered_at", "error_message"])
        ChatNotificationChannel.objects.filter(pk=delivery.channel_id).update(last_delivery_at=now, updated_at=now)
        return {"success": True, "delivery_id": delivery.pk}
    except Exception as exc:
        delivery.status = ChatNotificationDeliveryStatus.FAILED
        delivery.error_message = str(exc)
        delivery.save(update_fields=["response_status", "status", "error_message"])
        return {"success": False, "delivery_id": delivery.pk, "error": str(exc)}
