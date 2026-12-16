from unittest.mock import Mock, patch

from django.test import SimpleTestCase, override_settings

from apps.dashboard.services.deployment_readiness_service import (
    CHECK_PASS,
    check_redis_connection,
)
from apps.dashboard.services.system_health_service import (
    STATUS_DOWN,
    STATUS_HEALTHY,
    check_redis,
)


class RedisHealthTests(SimpleTestCase):
    @staticmethod
    def redis_client(version):
        client = Mock()
        client.ping.return_value = True
        client.info.return_value = {"redis_version": version}
        return client

    @override_settings(CELERY_BROKER_URL="redis://redis.example:6379/0")
    @patch("redis.from_url")
    def test_unsupported_redis_version_is_reported_as_down(self, from_url):
        from_url.return_value = self.redis_client("3.0.504")

        result = check_redis()

        self.assertEqual(result.status, STATUS_DOWN)
        self.assertIn("unsupported", result.message)
        self.assertEqual(result.details["redis_version"], "3.0.504")

    @override_settings(CELERY_BROKER_URL="redis://redis.example:6379/0")
    @patch("redis.from_url")
    def test_supported_redis_version_passes_health_and_readiness(self, from_url):
        from_url.return_value = self.redis_client("7.2.5")

        health_result = check_redis()
        readiness_result = check_redis_connection()

        self.assertEqual(health_result.status, STATUS_HEALTHY)
        self.assertEqual(readiness_result["status"], CHECK_PASS)
