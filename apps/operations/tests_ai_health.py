from unittest.mock import MagicMock, patch

from django.test import SimpleTestCase, override_settings

from apps.dashboard.services.deployment_readiness_service import (
    CHECK_FAIL,
    CHECK_PASS,
    check_ai_service_connection,
)
from apps.dashboard.services.system_health_service import (
    STATUS_DOWN,
    STATUS_HEALTHY,
    check_ai_service,
)


class AIServiceHealthTests(SimpleTestCase):
    @override_settings(AI_SERVICE_URL="http://127.0.0.1:8001")
    @patch("apps.dashboard.services.system_health_service.urllib_request.urlopen")
    def test_expected_health_payload_passes(self, urlopen):
        response = MagicMock()
        response.getcode.return_value = 200
        response.read.return_value = b'{"status":"ok"}'
        response.__enter__.return_value = response
        urlopen.return_value = response

        result = check_ai_service()
        readiness = check_ai_service_connection()

        self.assertEqual(result.status, STATUS_HEALTHY)
        self.assertEqual(readiness["status"], CHECK_PASS)
        self.assertEqual(urlopen.call_count, 2)

    @override_settings(AI_SERVICE_URL="http://127.0.0.1:8001")
    @patch("apps.dashboard.services.system_health_service.urllib_request.urlopen")
    def test_wrong_endpoint_fails_readiness(self, urlopen):
        response = MagicMock()
        response.getcode.return_value = 404
        response.read.return_value = b'{"detail":"Not found"}'
        response.__enter__.return_value = response
        urlopen.return_value = response

        result = check_ai_service()
        readiness = check_ai_service_connection()

        self.assertEqual(result.status, STATUS_DOWN)
        self.assertEqual(readiness["status"], CHECK_FAIL)
        self.assertIn("not reporting", result.message)
