from django.core.cache import cache
from django.db import connection
from django.http import HttpResponse, JsonResponse
from django.views.decorators.http import require_GET

from apps.operations.metrics import metrics_payload
from apps.dashboard.services.system_health_service import (
    STATUS_DOWN,
    get_system_health_summary,
)


@require_GET
def liveness_view(request):
    return JsonResponse({"status": "ok", "service": "docflow-web"})


@require_GET
def readiness_view(request):
    checks = {}
    try:
        with connection.cursor() as cursor:
            cursor.execute("SELECT 1")
            checks["database"] = cursor.fetchone()[0] == 1
    except Exception as exc:
        checks["database"] = False
        checks["database_error"] = str(exc)
    try:
        cache_key = "docflow-readiness-check"
        cache.set(cache_key, "ok", timeout=10)
        checks["cache"] = cache.get(cache_key) == "ok"
    except Exception as exc:
        checks["cache"] = False
        checks["cache_error"] = str(exc)
    ready = all(checks.get(key, False) for key in ("database", "cache"))
    return JsonResponse(
        {"status": "ok" if ready else "unavailable", "checks": checks},
        status=200 if ready else 503,
    )


@require_GET
def metrics_view(request):
    payload, content_type = metrics_payload()
    return HttpResponse(payload, content_type=content_type)


@require_GET
def deep_health_view(request):
    summary = get_system_health_summary()
    checks = []
    for item in summary["checks"]:
        checks.append({
            "name": item.name,
            "status": item.status,
            "message": item.message,
            "details": item.details,
            "checked_at": item.checked_at.isoformat(),
            "response_time_ms": item.response_time_ms,
        })
    return JsonResponse(
        {
            "status": summary["overall_status"],
            "message": summary["overall_message"],
            "checks": checks,
            "checked_at": summary["checked_at"].isoformat(),
        },
        status=503 if summary["overall_status"] == STATUS_DOWN else 200,
    )
