import shlex
import subprocess

from django.conf import settings
from django.utils import timezone

from apps.documents.models import DocumentAttachment, VirusScanStatus
from apps.documents.services.storage import local_file_path


class MalwareDetectedError(Exception):
    """Raised when the configured scanner reports an infected file."""


def scan_document_file(file_path):
    """Run the configured ClamAV-compatible command against one file."""

    if not getattr(settings, "CLAMAV_ENABLED", False):
        if getattr(settings, "REQUIRE_CLAMAV_SCAN", False):
            return {
                "status": VirusScanStatus.ERROR,
                "message": "Antivirus scanning is required but ClamAV is not enabled.",
            }
        return {
            "status": VirusScanStatus.CLEAN,
            "message": "Antivirus scanning is disabled by configuration.",
        }

    command = shlex.split(getattr(settings, "CLAMAV_COMMAND", "clamscan --no-summary"))
    command.append(file_path)
    try:
        result = subprocess.run(
            command,
            capture_output=True,
            text=True,
            timeout=getattr(settings, "CLAMAV_TIMEOUT", 60),
            check=False,
        )
    except (OSError, subprocess.TimeoutExpired) as error:
        return {
            "status": VirusScanStatus.ERROR,
            "message": f"Antivirus scanner failed: {error}",
        }

    output = "\n".join(item for item in [result.stdout, result.stderr] if item).strip()
    if result.returncode == 0:
        return {"status": VirusScanStatus.CLEAN, "message": output or "No threats found."}
    if result.returncode == 1:
        return {"status": VirusScanStatus.INFECTED, "message": output or "Threat detected."}
    return {"status": VirusScanStatus.ERROR, "message": output or "Scanner returned an error."}


def scan_attachment(attachment):
    attachment.virus_scan_status = VirusScanStatus.SCANNING
    attachment.virus_scan_message = "Scanning document."
    attachment.save(update_fields=["virus_scan_status", "virus_scan_message"])

    with local_file_path(attachment.file) as file_path:
        result = scan_document_file(file_path)
    attachment.virus_scan_status = result["status"]
    attachment.virus_scan_message = result["message"]
    attachment.virus_scanned_at = timezone.now()
    attachment.save(
        update_fields=[
            "virus_scan_status",
            "virus_scan_message",
            "virus_scanned_at",
        ]
    )
    if result["status"] == VirusScanStatus.INFECTED:
        raise MalwareDetectedError(result["message"])
    if result["status"] == VirusScanStatus.ERROR:
        raise RuntimeError(result["message"])
    return result
