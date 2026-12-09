import time
import uuid

from apps.operations.metrics import HTTP_REQUEST_COUNT, HTTP_REQUEST_LATENCY
from apps.operations.error_reporting import capture_exception
import logging


logger = logging.getLogger("apps.http")


class RequestTracingMiddleware:
    def __init__(self, get_response):
        self.get_response = get_response

    def __call__(self, request):
        request_id = request.headers.get("X-Request-ID") or str(uuid.uuid4())
        trace_id = request.headers.get("X-Trace-ID") or request_id
        request.request_id = request_id
        request.trace_id = trace_id
        started_at = time.perf_counter()
        try:
            response = self.get_response(request)
        except Exception as exc:
            path = request.path[:200]
            HTTP_REQUEST_COUNT.labels(request.method, path, "500").inc()
            HTTP_REQUEST_LATENCY.labels(request.method, path).observe(time.perf_counter() - started_at)
            capture_exception(exc, request=request)
            raise
        path = request.path[:200]
        duration_ms = round((time.perf_counter() - started_at) * 1000, 2)
        HTTP_REQUEST_COUNT.labels(request.method, path, str(response.status_code)).inc()
        HTTP_REQUEST_LATENCY.labels(request.method, path).observe(duration_ms / 1000)
        logger.info(
            "HTTP request completed",
            extra={
                "event": "http_request",
                "request_id": request_id,
                "trace_id": trace_id,
                "method": request.method,
                "path": path,
                "status_code": response.status_code,
                "duration_ms": duration_ms,
                "user_id": getattr(getattr(request, "user", None), "pk", None),
            },
        )
        response["X-Request-ID"] = request_id
        response["X-Trace-ID"] = trace_id
        return response
