from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.document_common import can_correct_document_text, get_visible_attachment
from apps.api.permissions import HasActiveWorkspace
from apps.audit.models import AuditAction
from apps.audit.services.audit_logger import create_audit_log
from apps.documents.tasks import queue_ai_reprocessing


class AttachmentAIReprocessAPIView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, attachment_pk):
        attachment = get_visible_attachment(request.user, attachment_pk)
        if not attachment:
            return Response({"detail": "Not found."}, status=404)
        if not can_correct_document_text(request.user, attachment):
            return Response({"detail": "You do not have permission to reprocess this document."}, status=403)
        task = queue_ai_reprocessing(attachment.pk, request.user.pk)
        create_audit_log(
            request=request,
            organization=attachment.request.organization,
            action=AuditAction.UPDATED,
            model_name="DocumentAttachment",
            object_id=attachment.pk,
            message=(
                f"AI reprocessing {'queued' if task else 'failed to queue'} "
                "through the API."
            ),
            extra_data={
                "request_id": attachment.request_id,
                "task_id": task.id if task else None,
                "queued": bool(task),
            },
        )
        attachment.refresh_from_db()
        return Response({
            "success": bool(task),
            "queued": bool(task),
            "task_id": task.id if task else None,
            "processing_status": attachment.processing_status,
            "ai_summary": attachment.ai_summary,
            "ai_category": attachment.ai_category,
            "risk_level": attachment.risk_level,
            "detail": (
                "AI processing queued."
                if task
                else "AI processing could not be queued."
            ),
        }, status=202 if task else 503)
