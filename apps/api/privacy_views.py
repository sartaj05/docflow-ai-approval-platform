from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.document_common import can_correct_document_text, get_visible_attachment
from apps.api.permissions import HasActiveWorkspace
from apps.documents.models import DocumentPrivacyScan
from apps.documents.services.pii_redaction import scan_and_redact_text


def _serialize(attachment):
    scan = getattr(attachment, "privacy_scan", None)
    if not scan:
        return {"attachment_id": attachment.pk, "finding_count": 0, "pii_types": [], "findings": [], "redacted_text": ""}
    return {
        "attachment_id": attachment.pk,
        "finding_count": scan.finding_count,
        "pii_types": scan.pii_types,
        "findings": scan.findings,
        "redacted_text": scan.redacted_text,
        "scanned_at": scan.scanned_at,
    }


class DocumentPrivacyScanView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request, attachment_pk):
        attachment = get_visible_attachment(request.user, attachment_pk)
        if not attachment:
            return Response({"detail": "Not found."}, status=404)
        return Response(_serialize(attachment))

    def post(self, request, attachment_pk):
        attachment = get_visible_attachment(request.user, attachment_pk)
        if not attachment:
            return Response({"detail": "Not found."}, status=404)
        if not can_correct_document_text(request.user, attachment):
            return Response({"detail": "You do not have permission to run a privacy scan."}, status=403)
        result = scan_and_redact_text(attachment.manual_corrected_text or attachment.extracted_text)
        DocumentPrivacyScan.objects.update_or_create(
            attachment=attachment,
            defaults={**result, "scanned_by": request.user},
        )
        attachment.refresh_from_db()
        return Response(_serialize(attachment))
