import os

from django.conf import settings
from django.http import FileResponse
from django.utils import timezone
from rest_framework import serializers
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import (
    HasActiveWorkspace,
    can_manage_request,
    get_user_organization,
    scoped_requests,
)
from apps.audit.models import AuditAction
from apps.audit.services.audit_logger import create_audit_log
from apps.documents.models import (
    DocumentBundle,
    DocumentAttachment,
    VirusScanStatus,
    calculate_file_sha256,
    validate_document_file_for_organization,
)
from apps.documents.tasks import queue_document_processing
from apps.documents.services.document_security import (
    download_restriction_reason,
    security_headers,
    watermark_text,
    watermarked_file,
)


class AttachmentUploadInputSerializer(serializers.Serializer):
    file = serializers.FileField()
    ocr_language = serializers.CharField(required=False, allow_blank=True, max_length=100)
    translation_language = serializers.CharField(required=False, allow_blank=True, max_length=20)

    def validate_ocr_language(self, value):
        supported = set(getattr(settings, "OCR_SUPPORTED_LANGUAGES", ["eng"]))
        parts = [part for part in value.split("+") if part]
        if parts and not all(part in supported for part in parts):
            raise serializers.ValidationError("One or more OCR languages are not supported.")
        return value

    def validate_translation_language(self, value):
        supported = set(getattr(settings, "TRANSLATION_SUPPORTED_LANGUAGES", ["en"]))
        if value and value not in supported:
            raise serializers.ValidationError("Translation language is not supported.")
        return value

    def validate_file(self, uploaded_file):
        organization = get_user_organization(self.context["request"].user)
        if not organization:
            raise serializers.ValidationError("An active organization is required.")

        try:
            validate_document_file_for_organization(
                uploaded_file,
                organization=organization,
            )
        except Exception as error:
            raise serializers.ValidationError(str(error))
        return uploaded_file


class AttachmentSerializer(serializers.ModelSerializer):
    uploaded_by_name = serializers.SerializerMethodField()
    download_url = serializers.SerializerMethodField()
    bundle_id = serializers.IntegerField(read_only=True)

    class Meta:
        model = DocumentAttachment
        fields = [
            "id",
            "bundle_id",
            "original_filename",
            "file_type",
            "file_size",
            "file_sha256",
            "ai_processed",
            "ai_confidence",
            "ai_review_status",
            "ai_reviewed_by_id",
            "ai_reviewed_at",
            "ai_review_note",
            "ai_summary",
            "ai_category",
            "risk_level",
            "risk_notes",
            "ocr_used",
            "ocr_language",
            "ocr_confidence",
            "ocr_status",
            "translation_language",
            "translated_text",
            "translation_status",
            "translation_error",
            "processing_error",
            "processing_status",
            "processing_started_at",
            "processing_finished_at",
            "processing_attempts",
            "virus_scan_status",
            "virus_scan_message",
            "virus_scanned_at",
            "uploaded_by_name",
            "created_at",
            "download_url",
        ]

    def get_uploaded_by_name(self, obj):
        return obj.uploaded_by.display_name if obj.uploaded_by_id else None

    def get_download_url(self, obj):
        request = self.context.get("request")
        path = f"/api/v1/attachments/{obj.pk}/download/"
        return request.build_absolute_uri(path) if request else path


class RequestAttachmentListView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get_request(self, user, request_pk):
        return scoped_requests(user).filter(pk=request_pk).first()

    def get(self, request, request_pk):
        document_request = self.get_request(request.user, request_pk)
        if not document_request:
            return Response({"detail": "Not found."}, status=404)
        attachments = document_request.attachments.select_related("uploaded_by")
        return Response(AttachmentSerializer(
            attachments,
            many=True,
            context={"request": request},
        ).data)

    def post(self, request, request_pk):
        document_request = self.get_request(request.user, request_pk)
        if not document_request:
            return Response({"detail": "Not found."}, status=404)
        if not can_manage_request(request.user, document_request):
            return Response(
                {"detail": "Documents can be uploaded only to your own draft requests."},
                status=403,
            )

        serializer = AttachmentUploadInputSerializer(
            data=request.data,
            context={"request": request},
        )
        serializer.is_valid(raise_exception=True)
        uploaded_file = serializer.validated_data["file"]
        file_sha256 = calculate_file_sha256(uploaded_file)
        duplicate = document_request.attachments.filter(
            file_sha256=file_sha256,
        ).first()
        if duplicate:
            return Response(
                {
                    "detail": "This document is already attached to the request.",
                    "duplicate_attachment_id": duplicate.pk,
                },
                status=409,
            )
        attachment = DocumentAttachment.objects.create(
            request=document_request,
            ocr_language=serializer.validated_data.get("ocr_language", ""),
            translation_language=serializer.validated_data.get("translation_language", ""),
            uploaded_by=request.user,
            file=uploaded_file,
            original_filename=os.path.basename(uploaded_file.name),
            file_type=os.path.splitext(uploaded_file.name)[1].lower().lstrip("."),
            file_size=uploaded_file.size,
            file_sha256=file_sha256,
        )

        task = queue_document_processing(attachment.pk)

        create_audit_log(
            request=request,
            organization=document_request.organization,
            action=AuditAction.UPLOADED,
            model_name="DocumentAttachment",
            object_id=attachment.pk,
            message=f"Document '{attachment.original_filename}' uploaded through the API.",
            extra_data={
                "request_id": document_request.pk,
                "file_size": attachment.file_size,
                "processing_status": attachment.processing_status,
                "processing_task_id": task.id if task else None,
            },
        )
        attachment.refresh_from_db()
        return Response(
            AttachmentSerializer(attachment, context={"request": request}).data,
            status=201,
        )


class BulkAttachmentUploadView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, request_pk):
        document_request = scoped_requests(request.user).filter(pk=request_pk).first()
        if not document_request:
            return Response({"detail": "Not found."}, status=404)
        if not can_manage_request(request.user, document_request):
            return Response(
                {"detail": "Documents can be uploaded only to your own draft requests."},
                status=403,
            )

        uploaded_files = request.FILES.getlist("files")
        if not uploaded_files:
            return Response({"detail": "At least one file is required under 'files'."}, status=400)
        max_files = getattr(settings, "MAX_BULK_UPLOAD_FILES", 20)
        if len(uploaded_files) > max_files:
            return Response(
                {"detail": f"A bulk upload can contain at most {max_files} files."},
                status=400,
            )

        bundle = DocumentBundle.objects.create(
            request=document_request,
            name=(
                request.data.get("bundle_name")
                or f"Bulk upload {timezone.now():%Y-%m-%d %H:%M}"
            )[:150],
            created_by=request.user,
        )
        ocr_language = request.data.get("ocr_language", "")
        translation_language = request.data.get("translation_language", "")
        language_serializer = AttachmentUploadInputSerializer(
            data={
                "file": uploaded_files[0],
                "ocr_language": ocr_language,
                "translation_language": translation_language,
            },
            context={"request": request},
        )
        language_serializer.is_valid(raise_exception=True)
        created = []
        errors = []
        seen_hashes = set(document_request.attachments.values_list("file_sha256", flat=True))
        for uploaded_file in uploaded_files:
            try:
                validate_document_file_for_organization(
                    uploaded_file,
                    organization=document_request.organization,
                )
                file_sha256 = calculate_file_sha256(uploaded_file)
                if file_sha256 in seen_hashes:
                    raise ValueError("This document is already attached to the request.")
                attachment = DocumentAttachment.objects.create(
                    request=document_request,
                    bundle=bundle,
                    ocr_language=ocr_language,
                    translation_language=translation_language,
                    uploaded_by=request.user,
                    file=uploaded_file,
                    original_filename=os.path.basename(uploaded_file.name),
                    file_type=os.path.splitext(uploaded_file.name)[1].lower().lstrip("."),
                    file_size=uploaded_file.size,
                    file_sha256=file_sha256,
                )
                seen_hashes.add(file_sha256)
                task = queue_document_processing(attachment.pk)
                created.append(attachment)
                create_audit_log(
                    request=request,
                    organization=document_request.organization,
                    action=AuditAction.UPLOADED,
                    model_name="DocumentAttachment",
                    object_id=attachment.pk,
                    message=f"Document '{attachment.original_filename}' uploaded in bundle '{bundle.name}'.",
                    extra_data={
                        "request_id": document_request.pk,
                        "bundle_id": bundle.pk,
                        "processing_task_id": task.id if task else None,
                    },
                )
            except Exception as error:
                errors.append({"filename": uploaded_file.name, "error": str(error)})

        if not created:
            bundle.delete()
            return Response({"detail": "No files were uploaded.", "errors": errors}, status=409)
        return Response(
            {
                "bundle_id": bundle.pk,
                "bundle_name": bundle.name,
                "attachments": AttachmentSerializer(
                    created,
                    many=True,
                    context={"request": request},
                ).data,
                "errors": errors,
            },
            status=201,
        )


class AttachmentDownloadView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request, attachment_pk):
        attachment = (
            DocumentAttachment.objects.select_related("request")
            .filter(pk=attachment_pk)
            .first()
        )
        if not attachment or not scoped_requests(request.user).filter(pk=attachment.request_id).exists():
            return Response({"detail": "Not found."}, status=404)
        restriction = download_restriction_reason(request.user, attachment)
        if restriction:
            return Response(
                {
                    "detail": restriction,
                    "virus_scan_status": attachment.virus_scan_status,
                },
                status=423,
            )

        create_audit_log(
            request=request,
            organization=attachment.request.organization,
            action=AuditAction.DOWNLOADED,
            model_name="DocumentAttachment",
            object_id=attachment.pk,
            message=f"Document '{attachment.original_filename}' downloaded through the API.",
            extra_data={"request_id": attachment.request_id},
        )
        filename = os.path.basename(attachment.original_filename)
        label = watermark_text(request.user, attachment)
        stream, watermarked = watermarked_file(attachment.file.open("rb"), label)
        response = FileResponse(
            stream,
            as_attachment=True,
            filename=filename,
        )
        for key, value in security_headers(label, watermarked).items():
            response[key] = value
        return response
