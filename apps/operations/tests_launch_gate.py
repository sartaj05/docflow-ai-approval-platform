from io import StringIO
from types import SimpleNamespace
from unittest.mock import patch

from django.core.management import CommandError, call_command
from django.test import SimpleTestCase


def _readiness(status="PASS"):
    return {
        "overall_status": status,
        "checks": [
            {
                "key": "database",
                "title": "Database Connection",
                "status": status,
                "message": "Database connection is working.",
                "recommendation": "",
                "details": {},
            }
        ],
    }


def _health(status="HEALTHY"):
    return {
        "overall_status": status,
        "checks": [
            SimpleNamespace(
                name="Database",
                status=status,
                message="Database connection is healthy.",
                details={},
            )
        ],
    }


class LaunchGateCommandTests(SimpleTestCase):
    @patch(
        "apps.operations.management.commands.launch_gate.get_system_health_summary",
        return_value=_health(),
    )
    @patch(
        "apps.operations.management.commands.launch_gate.get_deployment_readiness_summary",
        return_value=_readiness(),
    )
    def test_passes_when_all_checks_are_green(self, readiness, health):
        output = StringIO()

        call_command("launch_gate", stdout=output)

        self.assertIn("Launch gate passed.", output.getvalue())

    @patch(
        "apps.operations.management.commands.launch_gate.get_system_health_summary",
        return_value=_health("DOWN"),
    )
    @patch(
        "apps.operations.management.commands.launch_gate.get_deployment_readiness_summary",
        return_value=_readiness("FAIL"),
    )
    def test_fails_when_a_critical_check_is_not_green(self, readiness, health):
        with self.assertRaises(CommandError):
            call_command("launch_gate", stdout=StringIO())
