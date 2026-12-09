from prometheus_client import CONTENT_TYPE_LATEST, Counter, Histogram, generate_latest


HTTP_REQUEST_COUNT = Counter(
    "docflow_http_requests_total",
    "Total HTTP requests handled by DocFlow.",
    ["method", "path", "status"],
)
HTTP_REQUEST_LATENCY = Histogram(
    "docflow_http_request_duration_seconds",
    "HTTP request duration in seconds.",
    ["method", "path"],
)
HTTP_REQUEST_ERRORS = Counter(
    "docflow_http_request_errors_total",
    "Unhandled HTTP request errors recorded by DocFlow.",
    ["method", "path", "exception"],
)


def metrics_payload():
    return generate_latest(), CONTENT_TYPE_LATEST
