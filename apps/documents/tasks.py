import logging

from celery import shared_task
from django.db import transaction
from django.utils import timezone

from apps.accounts.models import User
from apps.documents.models import DocumentAttachment, ProcessingStatus, VirusScanStatus
from apps.documents.services.ai_processor import process_attachment_with_ai
from apps.documents.services.ai_reprocessor import rerun_ai_for_attachment
from apps.documents.services.document_processor import process_document_file
from apps.documents.services.antivirus import MalwareDetectedError, scan_attachment
from apps.documents.services.translation import translate_document_text

logger = logging.getLogger(__name__)


class DocumentProcessingError(Exception):
    """Raised when extraction or AI processing cannot complete."""


def _mark_processing_started(attachment):
    now = timezone.now()
    attachment.processing_status = ProcessingStatus.PROCESSING
    attachment.processing_attempts += 1
    attachment.processing_started_at = now
    attachment.processing_finished_at = None
    attachment.save(
        update_fields=[
            "processing_status",
            "processing_attempts",
            "processing_started_at",
            "processing_finished_at",
        ]
    )


@transaction.atomic
def _claim_document_for_processing(attachment_id):
    attachment = (
        DocumentAttachment.objects.select_for_update()
        .select_related("request", "request__organization")
        .filter(pk=attachment_id)
        .first()
    )
    if not attachment:
        return None, "missing"
    if attachment.processing_status == ProcessingStatus.COMPLETED:
        return None, "completed"
    if attachment.processing_status == ProcessingStatus.PROCESSING:
        return None, "processing"
    _mark_processing_started(attachment)
    return attachment, "claimed"


def _mark_processing_failed(attachment, error):
    attachment.processing_status = ProcessingStatus.FAILED
    attachment.processing_error = str(error)
    attachment.processing_finished_at = timezone.now()
    attachment.save(
        update_fields=[
            "processing_status",
            "processing_error",
            "processing_finished_at",
        ]
    )


def _mark_processing_queued(attachment, error=""):
    attachment.processing_status = ProcessingStatus.QUEUED
    attachment.processing_error = str(error or "")
    attachment.processing_finished_at = None
    attachment.save(
        update_fields=[
            "processing_status",
            "processing_error",
            "processing_finished_at",
        ]
    )


@shared_task(bind=True, max_retries=3)
def process_document_attachment_task(self, attachment_id):
    attachment, claim_state = _claim_document_for_processing(attachment_id)
    if claim_state == "missing":
        return {"success": False, "error": "Attachment not found."}
    if claim_state in {"completed", "processing"}:
        return {
            "success": True,
            "attachment_id": attachment_id,
            "skipped": claim_state,
        }

    try:
        try:
            scan_attachment(attachment)
        except MalwareDetectedError as exc:
            _mark_processing_failed(attachment, f"Quarantined: {exc}")
            return {
                "success": False,
                "attachment_id": attachment.pk,
                "quarantined": True,
                "error": str(exc),
            }

        processing = process_document_file(
            file_path=attachment.file.path,
            filename=attachment.original_filename,
            language=attachment.ocr_language,
        )
        attachment.extracted_text = processing.get("text", "") or ""
        attachment.ocr_used = processing.get("ocr_used", False)
        attachment.ocr_confidence = processing.get("ocr_confidence")
        attachment.ocr_status = processing.get("ocr_status", "NOT_REQUIRED")
        attachment.processing_error = processing.get("error", "") or ""
        translation = translate_document_text(
            attachment.extracted_text,
            attachment.translation_language,
            source_language=attachment.ocr_language or "auto",
        )
        attachment.translated_text = translation["text"]
        attachment.translation_status = translation["status"]
        attachment.translation_error = translation["error"]
        attachment.save(
            update_fields=[
                "extracted_text",
                "ocr_used",
                "ocr_confidence",
                "ocr_status",
                "processing_error",
                "translated_text",
                "translation_status",
                "translation_error",
            ]
        )

        if not attachment.extracted_text:
            raise DocumentProcessingError(
                attachment.processing_error or "No readable text found."
            )

        ai_result = process_attachment_with_ai(attachment=attachment)
        if not ai_result.get("success"):
            raise DocumentProcessingError(
                ai_result.get("error") or "AI processing failed."
            )

        attachment.refresh_from_db()
        attachment.processing_status = ProcessingStatus.COMPLETED
        attachment.processing_error = ""
        attachment.processing_finished_at = timezone.now()
        attachment.save(
            update_fields=[
                "processing_status",
                "processing_error",
                "processing_finished_at",
            ]
        )
        return {
            "success": True,
            "attachment_id": attachment.pk,
            "processing_attempts": attachment.processing_attempts,
        }
    except Exception as exc:
        logger.exception("Document processing failed for attachment %s", attachment_id)
        if self.request.retries < self.max_retries:
            _mark_processing_queued(attachment, error=exc)
            raise self.retry(
                exc=exc,
                countdown=min(300, 30 * (2 ** self.request.retries)),
            )

        _mark_processing_failed(attachment, exc)
        return {
            "success": False,
            "attachment_id": attachment.pk,
            "error": str(exc),
            "processing_attempts": attachment.processing_attempts,
        }


@shared_task(bind=True, max_retries=3)
def reprocess_attachment_ai_task(self, attachment_id, processed_by_id=None):
    attachment = DocumentAttachment.objects.filter(pk=attachment_id).first()
    if not attachment:
        return {"success": False, "error": "Attachment not found."}

    _mark_processing_started(attachment)

    try:
        processed_by = (
            User.objects.filter(pk=processed_by_id).first()
            if processed_by_id
            else None
        )
        result = rerun_ai_for_attachment(
            attachment=attachment,
            processed_by=processed_by,
        )
        if not result.get("success"):
            raise DocumentProcessingError(
                result.get("error") or "AI processing failed."
            )

        attachment.refresh_from_db()
        attachment.processing_status = ProcessingStatus.COMPLETED
        attachment.processing_error = ""
        attachment.processing_finished_at = timezone.now()
        attachment.save(
            update_fields=[
                "processing_status",
                "processing_error",
                "processing_finished_at",
            ]
        )
        return {
            "success": True,
            "attachment_id": attachment.pk,
            "history_id": result["history"].pk if result.get("history") else None,
        }
    except Exception as exc:
        logger.exception("AI reprocessing failed for attachment %s", attachment_id)
        if self.request.retries < self.max_retries:
            _mark_processing_queued(attachment, error=exc)
            raise self.retry(
                exc=exc,
                countdown=min(300, 30 * (2 ** self.request.retries)),
            )

        _mark_processing_failed(attachment, exc)
        return {
            "success": False,
            "attachment_id": attachment.pk,
            "error": str(exc),
        }


def queue_document_processing(attachment_id):
    """Queue extraction and AI work without failing the upload request."""

    attachment = DocumentAttachment.objects.filter(pk=attachment_id).first()
    if not attachment:
        return None

    _mark_processing_queued(attachment)
    try:
        return process_document_attachment_task.delay(attachment.pk)
    except Exception as exc:
        logger.exception("Unable to queue document processing for %s", attachment_id)
        _mark_processing_failed(
            attachment,
            f"Unable to queue document processing: {exc}",
        )
        return None


def queue_ai_reprocessing(attachment_id, processed_by_id=None):
    """Queue an AI-only reprocessing run without blocking the request."""

    attachment = DocumentAttachment.objects.filter(pk=attachment_id).first()
    if not attachment:
        return None

    _mark_processing_queued(attachment)
    try:
        return reprocess_attachment_ai_task.delay(attachment.pk, processed_by_id)
    except Exception as exc:
        logger.exception("Unable to queue AI reprocessing for %s", attachment_id)
        _mark_processing_failed(
            attachment,
            f"Unable to queue AI processing: {exc}",
        )
        return None
