import io
import os

from django.utils import timezone

from apps.accounts.models import UserRole
from apps.documents.models import (
    DocumentDLPScan,
    DocumentSecurityPolicy,
    VirusScanStatus,
)
from apps.documents.services.pii_redaction import scan_and_redact_text


def get_security_policy(organization):
    if not organization:
        return None
    return DocumentSecurityPolicy.objects.filter(organization=organization).first()


def scan_attachment_for_dlp(attachment, scanned_by=None):
    """Run the deterministic DLP rules against extracted or corrected text."""

    text = attachment.manual_corrected_text or attachment.extracted_text or ""
    result = scan_and_redact_text(text)
    findings = [
        {
            **finding,
            "rule": f"PII_{finding['type']}",
            "severity": "HIGH" if finding["type"] in {"CARD_NUMBER", "GOVERNMENT_ID"} else "MEDIUM",
        }
        for finding in result["findings"]
    ]
    scan, _ = DocumentDLPScan.objects.update_or_create(
        attachment=attachment,
        defaults={
            "status": DocumentDLPScan.Status.COMPLETED,
            "rules": ["PII_EMAIL", "PII_PHONE", "PII_CARD_NUMBER", "PII_GOVERNMENT_ID"],
            "findings": findings,
            "finding_count": len(findings),
            "scanned_by": scanned_by,
            "error_message": "",
        },
    )
    return scan


def download_restriction_reason(user, attachment):
    """Return a user-facing reason when policy prevents a download."""

    if attachment.virus_scan_status != VirusScanStatus.CLEAN:
        return "This document is unavailable until virus scanning completes successfully."
    policy = get_security_policy(attachment.request.organization)
    if not policy:
        return None
    profile = getattr(user, "profile", None)
    role = getattr(profile, "role", None)
    allowed_roles = policy.allowed_download_roles or []
    if allowed_roles and role not in allowed_roles and not user.is_superuser:
        return "Your role is not permitted to download this document."
    scan = getattr(attachment, "dlp_scan", None)
    if policy.require_dlp_scan and not scan:
        return "This document must complete DLP scanning before it can be downloaded."
    if policy.block_download_on_dlp and scan and scan.finding_count:
        return "This document cannot be downloaded while DLP findings remain."
    return None


def watermark_text(user, attachment):
    policy = get_security_policy(attachment.request.organization)
    if not policy or not policy.watermark_enabled:
        return ""
    template = policy.watermark_text or "{organization} | {user} | {filename}"
    values = {
        "organization": attachment.request.organization.name,
        "user": getattr(user, "display_name", str(user)),
        "filename": attachment.original_filename,
    }
    return template.format_map(values)[:255]


def watermarked_file(file_obj, label):
    """Return a seekable file object with a diagonal PDF watermark when possible."""

    if not label:
        return file_obj, False
    filename = os.path.basename(getattr(file_obj, "name", ""))
    if not filename.lower().endswith(".pdf"):
        return file_obj, False
    try:
        import fitz
    except ImportError:
        return file_obj, False

    file_obj.seek(0)
    source = file_obj.read()
    document = fitz.open(stream=source, filetype="pdf")
    for page in document:
        page.insert_textbox(
            page.rect,
            label,
            fontsize=8,
            color=(0.65, 0.65, 0.65),
            rotate=45,
            align=1,
            overlay=True,
        )
    output = io.BytesIO(document.tobytes())
    output.name = filename
    document.close()
    return output, True


def security_headers(label, watermarked):
    headers = {
        "X-Content-Type-Options": "nosniff",
        "Cache-Control": "private, no-store",
    }
    if label:
        headers["X-DocFlow-Watermark"] = label
        headers["X-DocFlow-Watermarked"] = "true" if watermarked else "metadata-only"
    return headers
