import json
import logging
from functools import partial

from django.db import transaction

from apps.integrations.models import WebhookDelivery, WebhookEndpoint

logger = logging.getLogger(__name__)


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
    created = []
    for endpoint in endpoints:
        if not endpoint.subscribes_to(event_type):
            continue
        delivery = WebhookDelivery.objects.create(
            endpoint=endpoint,
            event_type=event_type,
            payload=payload,
        )
        transaction.on_commit(partial(_schedule_delivery, delivery.pk))
        created.append(delivery)
    return created


def serialize_webhook_payload(payload):
    return json.dumps(payload, separators=(",", ":"), sort_keys=True).encode("utf-8")
