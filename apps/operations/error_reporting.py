import logging

from django.conf import settings

from apps.operations.metrics import HTTP_REQUEST_ERRORS


logger = logging.getLogger("apps.errors")
_sentry_sdk = None


def initialize_error_monitoring():
    """Enable Sentry only when a DSN is explicitly configured."""

    global _sentry_sdk
    dsn = getattr(settings, "SENTRY_DSN", "")
    if not dsn:
        return False
    if _sentry_sdk is not None:
        return True
    try:
        import sentry_sdk
        from sentry_sdk.integrations.celery import CeleryIntegration
        from sentry_sdk.integrations.django import DjangoIntegration
    except ImportError:
        logger.warning(
            "SENTRY_DSN is configured but sentry-sdk is not installed; "
            "external error monitoring is disabled."
        )
        return False

    sentry_sdk.init(
        dsn=dsn,
        environment=getattr(settings, "SENTRY_ENVIRONMENT", "production"),
        integrations=[DjangoIntegration(), CeleryIntegration()],
        send_default_pii=False,
        traces_sample_rate=getattr(settings, "SENTRY_TRACES_SAMPLE_RATE", 0.0),
    )
    _sentry_sdk = sentry_sdk
    return True


def capture_exception(exc, *, request=None):
    """Record an exception with correlation fields for external log shipping."""

    method = getattr(request, "method", "UNKNOWN")
    path = getattr(request, "path", "unknown")[:200]
    HTTP_REQUEST_ERRORS.labels(method, path, type(exc).__name__).inc()
    if _sentry_sdk is not None:
        with _sentry_sdk.push_scope() as scope:
            if request is not None:
                scope.set_tag("request_id", getattr(request, "request_id", ""))
                scope.set_tag("trace_id", getattr(request, "trace_id", ""))
            scope.capture_exception(exc)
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
