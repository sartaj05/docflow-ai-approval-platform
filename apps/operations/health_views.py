from django.core.cache import cache
from django.db import connection
from django.http import HttpResponse, JsonResponse
from django.views.decorators.http import require_GET

from apps.operations.metrics import metrics_payload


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
