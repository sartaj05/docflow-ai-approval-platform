from django.utils import timezone
from rest_framework import serializers
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import UserRole
from apps.api.document_common import get_visible_attachment
from apps.api.permissions import HasActiveWorkspace, scoped_requests
from apps.documents.models import AIReviewStatus, DocumentAttachment


def can_review_ai(user):
    return user.is_superuser or getattr(
        getattr(user, "profile", None), "role", None
    ) in {UserRole.ORG_ADMIN, UserRole.AUDITOR}


def review_data(attachment):
    return {
        "id": attachment.pk,
        "request_id": attachment.request_id,
        "request_number": attachment.request.request_number,
        "filename": attachment.original_filename,
        "ai_confidence": attachment.ai_confidence,
        "ai_review_status": attachment.ai_review_status,
        "ai_summary": attachment.ai_summary,
        "ai_category": attachment.ai_category,
        "ai_extracted_data": attachment.ai_extracted_data,
        "risk_level": attachment.risk_level,
        "risk_notes": attachment.risk_notes,
        "created_at": attachment.created_at,
    }


class AIReviewDecisionSerializer(serializers.Serializer):
    decision = serializers.ChoiceField(choices=["approve", "reject"])
    note = serializers.CharField(required=False, allow_blank=True, max_length=5000)


class AIReviewQueueView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not can_review_ai(request.user):
            return Response({"detail": "Only auditors and organization admins can review AI results."}, status=403)
        attachments = DocumentAttachment.objects.select_related("request").filter(
            request__in=scoped_requests(request.user),
            ai_review_status=AIReviewStatus.PENDING,
        ).order_by("created_at")
        return Response([review_data(item) for item in attachments[:100]])


class AIReviewDecisionView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, attachment_pk):
        if not can_review_ai(request.user):
            return Response({"detail": "Only auditors and organization admins can review AI results."}, status=403)
        attachment = get_visible_attachment(request.user, attachment_pk)
        if not attachment:
            return Response({"detail": "Not found."}, status=404)
        if attachment.ai_review_status != AIReviewStatus.PENDING:
            return Response({"detail": "This document is not waiting for review."}, status=409)
        serializer = AIReviewDecisionSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        decision = serializer.validated_data["decision"]
        attachment.ai_review_status = (
            AIReviewStatus.APPROVED if decision == "approve" else AIReviewStatus.REJECTED
        )
        attachment.ai_reviewed_by = request.user
        attachment.ai_reviewed_at = timezone.now()
        attachment.ai_review_note = serializer.validated_data.get("note", "")
        attachment.save(
            update_fields=[
                "ai_review_status",
                "ai_reviewed_by",
                "ai_reviewed_at",
                "ai_review_note",
            ]
        )
        return Response(review_data(attachment))
