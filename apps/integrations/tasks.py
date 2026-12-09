import hashlib
import hmac
import logging

import requests
from celery import shared_task
from django.utils import timezone

from apps.integrations.models import WebhookDelivery, WebhookDeliveryStatus
from apps.integrations.models import ChatNotificationDelivery
from apps.integrations.services.chat_notifications import send_chat_notification
from apps.integrations.services.webhook_service import (
    serialize_webhook_payload,
    validate_webhook_url,
)

logger = logging.getLogger(__name__)


@shared_task(bind=True, max_retries=4)
def deliver_webhook_task(self, delivery_id):
    delivery = (
        WebhookDelivery.objects.select_related("endpoint")
        .filter(pk=delivery_id)
        .first()
    )
    if not delivery:
        return {"success": False, "error": "Webhook delivery not found."}
    if not delivery.endpoint or not delivery.endpoint.is_active:
        delivery.status = WebhookDeliveryStatus.SKIPPED
        delivery.error_message = "Webhook endpoint is inactive or deleted."
        delivery.save(update_fields=["status", "error_message", "updated_at"])
        return {"success": False, "error": delivery.error_message}

    try:
        validate_webhook_url(delivery.endpoint.url, resolve=True)
    except ValueError as exc:
        delivery.status = WebhookDeliveryStatus.FAILED
        delivery.error_message = str(exc)
        delivery.save(update_fields=["status", "error_message", "updated_at"])
        return {"success": False, "delivery_id": delivery.pk, "error": str(exc)}


@shared_task
def deliver_chat_notification_task(delivery_id):
    delivery = ChatNotificationDelivery.objects.select_related("channel").filter(pk=delivery_id).first()
    if not delivery:
        return {"success": False, "error": "Chat delivery not found."}
    return send_chat_notification(delivery)

    now = timezone.now()
    delivery.attempt_count += 1
    delivery.status = WebhookDeliveryStatus.RETRYING
    delivery.next_retry_at = None
    delivery.save(update_fields=["attempt_count", "status", "next_retry_at", "updated_at"])

    body = serialize_webhook_payload(delivery.payload)
    signature = hmac.new(
        delivery.endpoint.get_decrypted_secret().encode("utf-8"),
        body,
        hashlib.sha256,
    ).hexdigest()

    try:
        response = requests.post(
            delivery.endpoint.url,
            data=body,
            headers={
                "Content-Type": "application/json",
                "User-Agent": "DocFlow-AI-Webhooks/1.0",
                "X-DocFlow-Event": delivery.event_type,
                "X-DocFlow-Delivery": str(delivery.event_id),
                "X-DocFlow-Idempotency-Key": delivery.idempotency_key,
                "X-DocFlow-Signature": f"sha256={signature}",
            },
            timeout=10,
            allow_redirects=False,
        )
        delivery.response_status = response.status_code
        delivery.response_body = response.text[:5000]
        if 200 <= response.status_code < 300:
            delivery.status = WebhookDeliveryStatus.SENT
            delivery.delivered_at = now
            delivery.error_message = ""
            delivery.endpoint.last_delivery_at = now
            delivery.endpoint.save(update_fields=["last_delivery_at", "updated_at"])
            delivery.save(
                update_fields=[
                    "response_status",
                    "response_body",
                    "status",
                    "delivered_at",
                    "error_message",
                    "updated_at",
                ]
            )
            return {"success": True, "delivery_id": delivery.pk}
        raise RuntimeError(f"Webhook returned HTTP {response.status_code}.")
    except Exception as exc:
        delivery.error_message = str(exc)
        if self.request.retries < self.max_retries:
            delivery.status = WebhookDeliveryStatus.RETRYING
            delivery.next_retry_at = now + timezone.timedelta(
                seconds=min(900, 30 * (2 ** self.request.retries))
            )
            delivery.save(
                update_fields=[
                    "response_status",
                    "response_body",
                    "status",
                    "error_message",
                    "next_retry_at",
                    "updated_at",
                ]
            )
            raise self.retry(exc=exc, countdown=min(900, 30 * (2 ** self.request.retries)))

        delivery.status = WebhookDeliveryStatus.FAILED
        delivery.save(
            update_fields=[
                "response_status",
                "response_body",
                "status",
                "error_message",
                "updated_at",
            ]
        )
        logger.exception("Webhook delivery failed permanently: %s", delivery_id)
        return {"success": False, "delivery_id": delivery.pk, "error": str(exc)}
