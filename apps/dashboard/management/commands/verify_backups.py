import json

from django.core.management.base import BaseCommand

from apps.dashboard.services.backup_export_service import verify_recent_backups


class Command(BaseCommand):
    help = "Verify recent backup artifacts without changing them."

    def add_arguments(self, parser):
        parser.add_argument("--limit", type=int, default=20)

    def handle(self, *args, **options):
        results = verify_recent_backups(limit=max(options["limit"], 1))
        self.stdout.write(json.dumps(results, default=str, indent=2))
        if any(not result.get("valid") for result in results):
            raise SystemExit(1)
