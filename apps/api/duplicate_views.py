from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace, scoped_requests
from apps.documents.models import DocumentAttachment, DocumentDuplicateMatch
from apps.documents.services.duplicate_detector import detect_duplicates


def _match_data(match, attachment_id):
    other = match.matched_attachment if match.attachment_id == attachment_id else match.attachment
    return {
        "id": match.pk,
        "attachment_id": other.pk,
        "request_id": other.request_id,
        "filename": other.original_filename,
        "match_type": match.match_type,
        "similarity": match.similarity,
        "is_confirmed": match.is_confirmed,
        "created_at": match.created_at,
    }


class AttachmentDuplicateView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def _attachment(self, request, attachment_pk):
        organization_requests = scoped_requests(request.user, request=request)
        return DocumentAttachment.objects.select_related("request").filter(
            pk=attachment_pk,
            request_id__in=organization_requests.values("pk"),
        ).first()

    def get(self, request, attachment_pk):
        attachment = self._attachment(request, attachment_pk)
        if not attachment:
            return Response({"detail": "Not found."}, status=404)
        matches = list(
            DocumentDuplicateMatch.objects.select_related(
                "attachment", "matched_attachment"
            ).filter(attachment=attachment)
        ) + list(
            DocumentDuplicateMatch.objects.select_related(
                "attachment", "matched_attachment"
            ).filter(matched_attachment=attachment)
        )
        return Response([_match_data(match, attachment.pk) for match in matches])

    def post(self, request, attachment_pk):
        attachment = self._attachment(request, attachment_pk)
        if not attachment:
            return Response({"detail": "Not found."}, status=404)
        try:
            threshold = float(request.data.get("threshold", 0.88))
            limit = int(request.data.get("limit", 25))
        except (TypeError, ValueError):
            return Response({"detail": "threshold and limit must be numeric."}, status=400)
        matches = detect_duplicates(attachment, threshold=threshold, limit=limit)
        return Response([_match_data(match, attachment.pk) for match in matches])
