from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.document_common import can_correct_document_text, get_visible_attachment
from apps.api.permissions import HasActiveWorkspace
from apps.documents.services.metadata_extractor import extract_document_metadata
from apps.documents.models import DocumentMetadata


def _serialize(attachment):
    metadata = getattr(attachment, "metadata", None)
    if not metadata:
        return {"attachment_id": attachment.pk, "document_type": "", "confidence": 0, "fields": {}, "needs_review": True}
    return {
        "attachment_id": attachment.pk,
        "document_type": metadata.document_type,
        "confidence": metadata.confidence,
        "fields": metadata.fields,
        "source": metadata.source,
        "needs_review": metadata.needs_review,
        "extracted_at": metadata.extracted_at,
    }


class DocumentMetadataView(APIView):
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
            return Response({"detail": "You do not have permission to refresh metadata."}, status=403)
        metadata = extract_document_metadata(attachment.extracted_text, attachment.original_filename)
        DocumentMetadata.objects.update_or_create(attachment=attachment, defaults=metadata)
        attachment.refresh_from_db()
        return Response(_serialize(attachment))
