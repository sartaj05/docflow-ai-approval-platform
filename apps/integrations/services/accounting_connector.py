import requests

from django.utils import timezone

from apps.integrations.models import AccountingSyncJob, AccountingSyncStatus
from apps.integrations.services.webhook_service import validate_webhook_url


class AccountingSyncError(RuntimeError):
    pass


def build_accounting_payload(document_request):
    return {
        "request_id": document_request.pk,
        "request_number": document_request.request_number,
        "title": document_request.title,
        "description": document_request.description,
        "category": document_request.category,
        "priority": document_request.priority,
        "status": document_request.status,
        "risk_level": document_request.risk_level or None,
        "organization_id": document_request.organization_id,
        "department_id": document_request.department_id,
    }


def sync_document_request(integration, document_request, idempotency_key=None):
    if integration.organization_id != document_request.organization_id:
        raise AccountingSyncError("The accounting integration and request must belong to the same organization.")
    key = idempotency_key or f"approval-request:{document_request.pk}"
    payload = build_accounting_payload(document_request)
    job, created = AccountingSyncJob.objects.get_or_create(
        integration=integration,
        idempotency_key=key,
        defaults={"document_request": document_request, "payload": payload},
    )
    if not created and job.status == AccountingSyncStatus.SENT:
        return job
    try:
        validate_webhook_url(integration.base_url)
        response = requests.post(
            integration.base_url.rstrip("/") + "/approval-requests",
            headers={
                "Authorization": f"Bearer {integration.get_access_token()}",
                "X-DocFlow-Idempotency-Key": job.idempotency_key,
            },
            json=payload,
            timeout=20,
            allow_redirects=False,
        )
        if response.status_code >= 400:
            raise AccountingSyncError(f"Accounting provider returned HTTP {response.status_code}.")
        try:
            provider_response = response.json()
        except ValueError:
            provider_response = {"body": response.text[:2000]}
        job.status = AccountingSyncStatus.SENT
        job.response = provider_response
        job.external_id = str(provider_response.get("id", provider_response.get("external_id", "")))
        job.error_message = ""
        job.completed_at = timezone.now()
        integration.last_synced_at = job.completed_at
        integration.last_sync_status = "SUCCESS"
        integration.last_sync_error = ""
        integration.save(update_fields=["last_synced_at", "last_sync_status", "last_sync_error", "updated_at"])
    except Exception as error:
        job.status = AccountingSyncStatus.FAILED
        job.error_message = str(error)
        job.completed_at = timezone.now()
        integration.last_sync_status = "FAILED"
        integration.last_sync_error = str(error)
        integration.save(update_fields=["last_sync_status", "last_sync_error", "updated_at"])
        job.save(update_fields=["status", "error_message", "completed_at"])
        if isinstance(error, AccountingSyncError):
            raise
        raise AccountingSyncError(str(error)) from error
    job.save(update_fields=["status", "response", "external_id", "error_message", "completed_at"])
    return job
