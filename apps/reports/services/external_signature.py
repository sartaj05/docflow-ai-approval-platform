from django.conf import settings
from django.utils import timezone
import requests

from apps.reports.models import (
    ElectronicSignatureRequest,
    ExternalSignatureEnvelope,
    SignatureProviderConfig,
)


class ExternalSignatureError(Exception):
    pass


def _provider_endpoint(config, external_id=None):
    base = config.api_base_url.rstrip("/")
    if config.provider == SignatureProviderConfig.Provider.DOCUSIGN:
        path = f"/restapi/v2.1/accounts/{config.account_id}/envelopes"
    else:
        path = "/api/rest/v6/agreements"
    return f"{base}{path}/{external_id}" if external_id else f"{base}{path}"


def _headers(config):
    return {
        "Authorization": f"Bearer {config.get_access_token()}",
        "Accept": "application/json",
        "Content-Type": "application/json",
    }


def _payload(signature_request):
    return {
        "emailSubject": f"Signature requested for {signature_request.document_request.request_number}",
        "signer": {
            "name": signature_request.signer.display_name,
            "email": signature_request.signer.email,
        },
        "document_request_id": signature_request.document_request_id,
        "expires_at": signature_request.expires_at.isoformat() if signature_request.expires_at else None,
    }


def send_signature_envelope(*, signature_request, provider_config):
    if provider_config.organization_id != signature_request.document_request.organization_id:
        raise ExternalSignatureError("Signature provider belongs to another organization.")
    try:
        response = requests.post(
            _provider_endpoint(provider_config),
            json=_payload(signature_request),
            headers=_headers(provider_config),
            timeout=getattr(settings, "SIGNATURE_PROVIDER_TIMEOUT", 20),
        )
        response.raise_for_status()
        data = response.json()
    except (requests.RequestException, ValueError) as exc:
        envelope, _ = ExternalSignatureEnvelope.objects.update_or_create(
            signature_request=signature_request,
            defaults={
                "provider_config": provider_config,
                "status": ExternalSignatureEnvelope.Status.FAILED,
                "last_error": str(exc),
            },
        )
        raise ExternalSignatureError(str(exc)) from exc

    external_id = str(data.get("envelopeId") or data.get("agreementId") or data.get("id") or "")
    if not external_id:
        raise ExternalSignatureError("Signature provider did not return an envelope id.")
    envelope, _ = ExternalSignatureEnvelope.objects.update_or_create(
        signature_request=signature_request,
        defaults={
            "provider_config": provider_config,
            "external_id": external_id,
            "status": ExternalSignatureEnvelope.Status.SENT,
            "signing_url": data.get("signingUrl") or data.get("signing_url") or "",
            "last_error": "",
            "sent_at": timezone.now(),
        },
    )
    return envelope


def sync_signature_envelope(envelope):
    response = requests.get(
        _provider_endpoint(envelope.provider_config, envelope.external_id),
        headers=_headers(envelope.provider_config),
        timeout=getattr(settings, "SIGNATURE_PROVIDER_TIMEOUT", 20),
    )
    response.raise_for_status()
    data = response.json()
    raw_status = str(data.get("status") or data.get("state") or "").upper()
    status_map = {
        "COMPLETED": ExternalSignatureEnvelope.Status.SIGNED,
        "SIGNED": ExternalSignatureEnvelope.Status.SIGNED,
        "DECLINED": ExternalSignatureEnvelope.Status.DECLINED,
        "EXPIRED": ExternalSignatureEnvelope.Status.EXPIRED,
    }
    envelope.status = status_map.get(raw_status, envelope.status)
    envelope.signing_url = data.get("signingUrl") or data.get("signing_url") or envelope.signing_url
    envelope.last_synced_at = timezone.now()
    if envelope.status == ExternalSignatureEnvelope.Status.SIGNED:
        envelope.signed_at = envelope.signed_at or timezone.now()
        envelope.signature_request.status = "SIGNED"
        envelope.signature_request.signed_at = envelope.signed_at
        envelope.signature_request.save(update_fields=["status", "signed_at", "updated_at"])
    envelope.save(update_fields=["status", "signing_url", "last_synced_at", "signed_at", "updated_at"])
    return envelope
