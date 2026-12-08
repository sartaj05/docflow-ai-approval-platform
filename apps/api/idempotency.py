import hashlib
from datetime import timedelta

from django.utils import timezone
from rest_framework.response import Response

from apps.api.models import IdempotencyKey


def _get_key(request):
    value = request.headers.get("Idempotency-Key", "").strip()
    return value or None


def _request_hash(request):
    return hashlib.sha256(request.body or b"").hexdigest()


def replay_idempotent_response(request):
    key = _get_key(request)
    if not key:
        return None
    if len(key) > 128:
        return Response({"detail": "Idempotency-Key must be 128 characters or fewer."}, status=400)
    cached = IdempotencyKey.objects.filter(
        user=request.user,
        key=key,
        path=request.path,
        expires_at__gt=timezone.now(),
    ).first()
    if not cached:
        return None
    if cached.request_hash != _request_hash(request):
        return Response(
            {"detail": "This Idempotency-Key was already used with a different request body."},
            status=409,
        )
    response = Response(cached.response_data, status=cached.status_code)
    response["Idempotency-Replayed"] = "true"
    return response


def store_idempotent_response(request, response):
    key = _get_key(request)
    if not key or not 200 <= response.status_code < 300:
        return
    organization_id = getattr(getattr(request.user, "profile", None), "organization_id", None)
    IdempotencyKey.objects.get_or_create(
        user=request.user,
        key=key,
        path=request.path,
        defaults={
            "method": request.method,
            "request_hash": _request_hash(request),
            "status_code": response.status_code,
            "response_data": response.data,
            "expires_at": timezone.now() + timedelta(hours=24),
        },
    )
