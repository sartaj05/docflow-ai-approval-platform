import json
import logging

from django.test import SimpleTestCase, TestCase

from apps.operations.logging import StructuredJsonFormatter


class StructuredLoggingTests(SimpleTestCase):
    def test_formatter_emits_correlation_fields_as_json(self):
        record = logging.LogRecord(
            name="test",
            level=logging.INFO,
            pathname=__file__,
            lineno=1,
            msg="request completed",
            args=(),
            exc_info=None,
        )
        record.event = "http_request"
        record.request_id = "request-123"
        record.trace_id = "trace-123"
        record.status_code = 200

        payload = json.loads(StructuredJsonFormatter().format(record))

        self.assertEqual(payload["event"], "http_request")
        self.assertEqual(payload["request_id"], "request-123")
        self.assertEqual(payload["status_code"], 200)


class RequestTracingObservabilityTests(TestCase):
    def test_health_response_returns_correlation_headers(self):
        response = self.client.get(
            "/health/live/",
            HTTP_X_REQUEST_ID="client-request",
            HTTP_X_TRACE_ID="client-trace",
        )

        self.assertEqual(response.status_code, 200)
        self.assertEqual(response["X-Request-ID"], "client-request")
        self.assertEqual(response["X-Trace-ID"], "client-trace")
