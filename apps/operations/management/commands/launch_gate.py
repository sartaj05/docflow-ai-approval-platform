import json

from django.core.management.base import BaseCommand, CommandError

from apps.dashboard.services.deployment_readiness_service import (
    CHECK_PASS,
    get_deployment_readiness_summary,
)
from apps.dashboard.services.system_health_service import (
    STATUS_HEALTHY,
    get_system_health_summary,
)


class Command(BaseCommand):
    help = (
        "Run the production launch gate. Every deployment and deep-health "
        "check must pass unless --allow-warnings is supplied."
    )

    def add_arguments(self, parser):
        parser.add_argument(
            "--allow-warnings",
            action="store_true",
            help="Allow WARNING checks, but still fail on DOWN/FAIL checks.",
        )
        parser.add_argument(
            "--json",
            action="store_true",
            dest="as_json",
            help="Print machine-readable JSON output.",
        )

    def handle(self, *args, **options):
        readiness = get_deployment_readiness_summary()
        deep_health = get_system_health_summary()
        allow_warnings = options["allow_warnings"]

        readiness_blockers = [
            check
            for check in readiness["checks"]
            if check["status"] != CHECK_PASS
            and not (allow_warnings and check["status"] == "WARNING")
        ]
        health_blockers = [
            check
            for check in deep_health["checks"]
            if check.status != STATUS_HEALTHY
            and not (allow_warnings and check.status == "WARNING")
        ]

        payload = {
            "ready": not readiness_blockers and not health_blockers,
            "allow_warnings": allow_warnings,
            "deployment_readiness": {
                "overall_status": readiness["overall_status"],
                "checks": readiness["checks"],
            },
            "deep_health": {
                "overall_status": deep_health["overall_status"],
                "checks": [
                    {
                        "name": check.name,
                        "status": check.status,
                        "message": check.message,
                        "details": check.details,
                    }
                    for check in deep_health["checks"]
                ],
            },
        }

        if options["as_json"]:
            self.stdout.write(json.dumps(payload, default=str, indent=2))
        else:
            self.stdout.write(
                self.style.SUCCESS("Launch gate passed.")
                if payload["ready"]
                else self.style.ERROR("Launch gate failed.")
            )
            for check in readiness["checks"]:
                self.stdout.write(
                    f"[deployment] {check['status']}: "
                    f"{check['title']} - {check['message']}"
                )
            for check in deep_health["checks"]:
                self.stdout.write(
                    f"[deep-health] {check.status}: "
                    f"{check.name} - {check.message}"
                )

        if readiness_blockers or health_blockers:
            raise CommandError(
                "Launch gate failed. Fix Redis, Celery, AI, database, SMTP, "
                "backup, security, and storage checks before public launch."
            )
