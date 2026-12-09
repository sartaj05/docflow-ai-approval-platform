import json
import ipaddress
import logging
import socket
from functools import partial
from urllib.parse import urlparse

from django.db import transaction

from apps.integrations.models import WebhookDelivery, WebhookEndpoint

logger = logging.getLogger(__name__)


def validate_webhook_url(url, *, resolve=False):
    """Reject webhook destinations that could target local infrastructure."""

    parsed = urlparse(str(url).strip())
    if parsed.scheme not in {"http", "https"}:
        raise ValueError("Webhook URLs must use http or https.")
    if not parsed.hostname:
        raise ValueError("Webhook URL must include a hostname.")
    if parsed.username or parsed.password:
        raise ValueError("Webhook URLs must not contain embedded credentials.")

    hostname = parsed.hostname.rstrip(".").lower()
    local_names = {"localhost", "localhost.localdomain", "ip6-localhost"}
    if hostname in local_names or hostname.endswith((".localhost", ".local")):
        raise ValueError("Webhook URLs may not target local hostnames.")

    addresses = set()
    try:
        addresses.add(str(ipaddress.ip_address(hostname)))
    except ValueError:
        if resolve:
            try:
                addresses.update(
                    str(item[4][0])
                    for item in socket.getaddrinfo(
                        hostname,
                        parsed.port or (443 if parsed.scheme == "https" else 80),
                        type=socket.SOCK_STREAM,
                    )
                )
            except socket.gaierror as exc:
                raise ValueError("Webhook hostname could not be resolved.") from exc

    for address in addresses:
        ip = ipaddress.ip_address(address)
        if (
            ip.is_loopback
            or ip.is_private
            or ip.is_link_local
            or ip.is_multicast
            or ip.is_reserved
            or ip.is_unspecified
        ):
            raise ValueError("Webhook URLs may not target private or local addresses.")

    return parsed


def build_webhook_payload(document_request, event_type, actor=None, approval_step=None):
    payload = {
        "id": str(document_request.pk),
        "request_number": document_request.request_number,
        "event": event_type,
        "title": document_request.title,
        "status": document_request.status,
        "category": document_request.category,
        "priority": document_request.priority,
        "risk_level": document_request.risk_level or None,
        "organization_id": document_request.organization_id,
        "department_id": document_request.department_id,
        "workflow_id": document_request.workflow_id,
        "workflow_version": document_request.workflow_version,
        "occurred_at": (
            document_request.updated_at.isoformat()
            if document_request.updated_at
            else None
        ),
        "actor": {
            "id": actor.id if actor else None,
            "name": actor.display_name if actor else None,
        },
    }
    if approval_step is not None:
        payload["approval_step"] = {
            "id": approval_step.id,
            "step_order": approval_step.step_order,
            "status": approval_step.status,
            "due_at": approval_step.due_at.isoformat() if approval_step.due_at else None,
        }
    return payload


def _schedule_delivery(delivery_id):
    from apps.integrations.tasks import deliver_webhook_task

    try:
        deliver_webhook_task.delay(delivery_id)
    except Exception as exc:
        logger.exception("Unable to queue webhook delivery %s", delivery_id)
        WebhookDelivery.objects.filter(pk=delivery_id).update(
            status="FAILED",
            error_message=f"Unable to queue webhook delivery: {exc}",
        )


def queue_webhook_event(document_request, event_type, actor=None, approval_step=None):
    """Create signed-delivery jobs for all matching active endpoints."""

    endpoints = WebhookEndpoint.objects.filter(
        organization_id=document_request.organization_id,
        is_active=True,
    )
    payload = build_webhook_payload(
        document_request,
        event_type,
        actor=actor,
        approval_step=approval_step,
    )
    from apps.integrations.services.automation import emit_automation_event
    emit_automation_event(
        document_request=document_request,
        event_type=event_type,
        event_key=": ".join(
            [str(event_type), str(document_request.pk), str(approval_step.pk if approval_step else "")]
        ).replace(": ", ":"),
        payload=payload,
    )
    queued = []
    for endpoint in endpoints:
        if not endpoint.subscribes_to(event_type):
            continue
        idempotency_key = ":".join(
            [
                "event",
                str(endpoint.pk),
                str(document_request.pk),
                str(event_type),
                str(approval_step.pk if approval_step else ""),
            ]
        )
        delivery, was_created = WebhookDelivery.objects.get_or_create(
            idempotency_key=idempotency_key,
            defaults={
                "endpoint": endpoint,
                "event_type": event_type,
                "payload": payload,
            },
        )
        if was_created:
            transaction.on_commit(partial(_schedule_delivery, delivery.pk))
        queued.append(delivery)
    from apps.integrations.services.chat_notifications import queue_chat_event
    queue_chat_event(document_request, event_type, payload)
    return queued


def serialize_webhook_payload(payload):
    return json.dumps(payload, separators=(",", ":"), sort_keys=True).encode("utf-8")
