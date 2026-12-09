import logging

from apps.operations.metrics import HTTP_REQUEST_ERRORS


logger = logging.getLogger("apps.errors")


def capture_exception(exc, *, request=None):
    """Record an exception with correlation fields for external log shipping."""

    method = getattr(request, "method", "UNKNOWN")
    path = getattr(request, "path", "unknown")[:200]
    HTTP_REQUEST_ERRORS.labels(method, path, type(exc).__name__).inc()
    logger.error(
        "Unhandled request exception",
        exc_info=(type(exc), exc, exc.__traceback__),
        extra={
            "event": "unhandled_exception",
            "request_id": getattr(request, "request_id", None),
            "trace_id": getattr(request, "trace_id", None),
            "method": method,
            "path": path,
            "exception_type": type(exc).__name__,
            "user_id": getattr(getattr(request, "user", None), "pk", None),
        },
    )
