import os
import hashlib

from django.conf import settings
from django.core.exceptions import ValidationError
from django.db import models


class ProcessingStatus(models.TextChoices):
    QUEUED = "QUEUED", "Queued"
    PROCESSING = "PROCESSING", "Processing"
    COMPLETED = "COMPLETED", "Completed"
    FAILED = "FAILED", "Failed"


class VirusScanStatus(models.TextChoices):
    PENDING = "PENDING", "Pending"
    SCANNING = "SCANNING", "Scanning"
    CLEAN = "CLEAN", "Clean"
    INFECTED = "INFECTED", "Infected"
    ERROR = "ERROR", "Scan Error"


class AIReviewStatus(models.TextChoices):
    NOT_REQUIRED = "NOT_REQUIRED", "Not Required"
    PENDING = "PENDING", "Pending Human Review"
    APPROVED = "APPROVED", "Approved by Reviewer"
    REJECTED = "REJECTED", "Rejected by Reviewer"


class TranslationStatus(models.TextChoices):
    NOT_REQUESTED = "NOT_REQUESTED", "Not Requested"
    COMPLETED = "COMPLETED", "Completed"
    FAILED = "FAILED", "Failed"


def document_upload_path(instance, filename):
    request_id = instance.request_id or "draft"
    return f"approval_documents/request_{request_id}/{filename}"


def validate_document_file_for_organization(file, organization=None):
    allowed_extensions = (
        organization.allowed_extensions_list
        if organization
        else getattr(
            settings,
            "ALLOWED_DOCUMENT_EXTENSIONS",
            [".pdf", ".jpg", ".jpeg", ".png", ".doc", ".docx"],
        )
    )
    max_upload_size = (
        organization.max_upload_size_bytes
        if organization
        else getattr(settings, "MAX_UPLOAD_SIZE", 10 * 1024 * 1024)
    )

    ext = os.path.splitext(file.name)[1].lower()

    if ext not in allowed_extensions:
        raise ValidationError(
            f"Unsupported file type '{ext}'. Allowed types: {', '.join(allowed_extensions)}"
        )

    if file.size > max_upload_size:
        max_size_mb = max_upload_size / (1024 * 1024)
        raise ValidationError(
            f"File size cannot exceed {max_size_mb:.0f} MB."
        )

    magic_signatures = {
        ".pdf": (b"%PDF",),
        ".jpg": (b"\xff\xd8\xff",),
        ".jpeg": (b"\xff\xd8\xff",),
        ".png": (b"\x89PNG\r\n\x1a\n",),
        ".doc": (b"\xd0\xcf\x11\xe0",),
        ".docx": (b"PK\x03\x04",),
    }
    allowed_content_types = {
        ".pdf": {"application/pdf"},
        ".jpg": {"image/jpeg"},
        ".jpeg": {"image/jpeg"},
        ".png": {"image/png"},
        ".doc": {"application/msword"},
        ".docx": {
            "application/vnd.openxmlformats-officedocument.wordprocessingml.document",
        },
    }
    content_type = getattr(file, "content_type", "")
    if content_type and content_type != "application/octet-stream":
        expected_types = allowed_content_types.get(ext, set())
        if expected_types and content_type.lower() not in expected_types:
            raise ValidationError(
                f"The uploaded content type '{content_type}' does not match its '{ext}' extension."
            )
    signatures = magic_signatures.get(ext)
    if signatures:
        current_position = file.tell() if hasattr(file, "tell") else 0
        file.seek(0)
        header = file.read(16)
        file.seek(current_position)
        if not any(header.startswith(signature) for signature in signatures):
            raise ValidationError(
                f"The uploaded file content does not match its '{ext}' extension."
            )


def validate_document_file(file):
    validate_document_file_for_organization(file)


def calculate_file_sha256(file):
    """Calculate a stable content hash without consuming the file stream."""

    opened_here = bool(getattr(file, "closed", False))
    if opened_here and hasattr(file, "open"):
        file.open("rb")
    current_position = file.tell() if hasattr(file, "tell") else 0
    try:
        file.seek(0)
        digest = hashlib.sha256()
        for chunk in iter(lambda: file.read(1024 * 1024), b""):
            digest.update(chunk)
        file.seek(current_position)
        return digest.hexdigest()
    finally:
        if opened_here and hasattr(file, "close"):
            file.close()


class DocumentBundle(models.Model):
    request = models.ForeignKey(
        "approvals.DocumentRequest",
        on_delete=models.CASCADE,
        related_name="document_bundles",
    )
    name = models.CharField(max_length=150)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_document_bundles",
        blank=True,
        null=True,
    )
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [models.Index(fields=["request", "created_at"])]

    def __str__(self):
        return f"{self.name} - {self.request.request_number}"

    @property
    def attachment_count(self):
        return self.attachments.count()


class DocumentAttachment(models.Model):
    request = models.ForeignKey(
        "approvals.DocumentRequest",
        on_delete=models.CASCADE,
        related_name="attachments",
    )

    bundle = models.ForeignKey(
        DocumentBundle,
        on_delete=models.SET_NULL,
        related_name="attachments",
        blank=True,
        null=True,
    )

    uploaded_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="uploaded_documents",
        blank=True,
        null=True,
    )

    file = models.FileField(
        upload_to=document_upload_path,
        validators=[validate_document_file],
    )

    original_filename = models.CharField(max_length=255)

    file_type = models.CharField(max_length=50, blank=True)

    file_size = models.PositiveIntegerField(default=0)

    file_sha256 = models.CharField(max_length=64, blank=True, default="", db_index=True)

    extracted_text = models.TextField(blank=True)

    ai_processed = models.BooleanField(default=False)

    ai_confidence = models.FloatField(
        blank=True,
        null=True,
        help_text="Normalized AI confidence score between 0 and 1.",
    )

    ai_review_status = models.CharField(
        max_length=20,
        choices=AIReviewStatus.choices,
        default=AIReviewStatus.NOT_REQUIRED,
        db_index=True,
    )

    ai_reviewed_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="reviewed_ai_documents",
        blank=True,
        null=True,
    )

    ai_reviewed_at = models.DateTimeField(blank=True, null=True)

    ai_review_note = models.TextField(blank=True)

    ai_summary = models.TextField(blank=True)

    ai_category = models.CharField(max_length=100, blank=True)

    ai_extracted_data = models.JSONField(default=dict, blank=True)
    ocr_used = models.BooleanField(default=False)

    ocr_language = models.CharField(max_length=100, blank=True, default="")

    translation_language = models.CharField(max_length=20, blank=True, default="")

    translated_text = models.TextField(blank=True)

    translation_status = models.CharField(
        max_length=20,
        choices=TranslationStatus.choices,
        default=TranslationStatus.NOT_REQUESTED,
    )

    translation_error = models.TextField(blank=True)

    ocr_confidence = models.FloatField(
        blank=True,
        null=True,
        help_text="Average OCR confidence score.",
    )

    ocr_status = models.CharField(
        max_length=30,
        default="NOT_REQUIRED",
        choices=[
            ("NOT_REQUIRED", "Not Required"),
            ("PENDING", "Pending"),
            ("SUCCESS", "Success"),
            ("LOW_CONFIDENCE", "Low Confidence"),
            ("FAILED", "Failed"),
            ("MANUAL_CORRECTED", "Manual Corrected"),
        ],
    )

    manual_corrected_text = models.TextField(blank=True)

    manual_corrected_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="manual_corrected_documents",
        blank=True,
        null=True,
    )

    manual_corrected_at = models.DateTimeField(blank=True, null=True)
    risk_level = models.CharField(max_length=20, blank=True)

    risk_notes = models.TextField(blank=True)

    processing_error = models.TextField(blank=True)

    processing_status = models.CharField(
        max_length=20,
        choices=ProcessingStatus.choices,
        default=ProcessingStatus.QUEUED,
        db_index=True,
    )

    processing_started_at = models.DateTimeField(blank=True, null=True)

    processing_finished_at = models.DateTimeField(blank=True, null=True)

    processing_attempts = models.PositiveIntegerField(default=0)

    virus_scan_status = models.CharField(
        max_length=20,
        choices=VirusScanStatus.choices,
        default=VirusScanStatus.PENDING,
        db_index=True,
    )

    virus_scan_message = models.TextField(blank=True)

    virus_scanned_at = models.DateTimeField(blank=True, null=True)

    storage_purged_at = models.DateTimeField(blank=True, null=True)

    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["request", "created_at"]),
            models.Index(fields=["uploaded_by", "created_at"]),
            models.Index(fields=["ai_processed"]),
            models.Index(fields=["risk_level"]),
        ]
        constraints = [
            models.UniqueConstraint(
                fields=["request", "file_sha256"],
                condition=~models.Q(file_sha256=""),
                name="unique_request_document_hash",
            ),
        ]

    def __str__(self):
        return self.original_filename

    @property
    def file_extension(self):
        return os.path.splitext(self.original_filename)[1].lower()

    @property
    def file_size_mb(self):
        if not self.file_size:
            return 0

        return round(self.file_size / (1024 * 1024), 2)

    @property
    def is_pdf(self):
        return self.file_extension == ".pdf"

    @property
    def is_image(self):
        return self.file_extension in [".jpg", ".jpeg", ".png"]

    @property
    def display_file_type(self):
        if self.file_type:
            return self.file_type.upper()

        ext = self.file_extension.replace(".", "")
        return ext.upper() if ext else "FILE"


class DocumentMetadata(models.Model):
    attachment = models.OneToOneField(
        DocumentAttachment,
        on_delete=models.CASCADE,
        related_name="metadata",
    )
    document_type = models.CharField(max_length=80, blank=True)
    confidence = models.FloatField(default=0)
    fields = models.JSONField(default=dict, blank=True)
    source = models.CharField(max_length=30, default="RULES")
    needs_review = models.BooleanField(default=False)
    extracted_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-extracted_at"]

    def __str__(self):
        return f"{self.attachment.original_filename} metadata"


class DocumentPrivacyScan(models.Model):
    attachment = models.OneToOneField(
        DocumentAttachment,
        on_delete=models.CASCADE,
        related_name="privacy_scan",
    )
    pii_types = models.JSONField(default=list, blank=True)
    findings = models.JSONField(default=list, blank=True)
    redacted_text = models.TextField(blank=True)
    finding_count = models.PositiveIntegerField(default=0)
    scanned_at = models.DateTimeField(auto_now=True)
    scanned_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="document_privacy_scans",
    )

    class Meta:
        ordering = ["-scanned_at"]

    def __str__(self):
        return f"Privacy scan for {self.attachment.original_filename}"


class DocumentDLPScan(models.Model):
    class Status(models.TextChoices):
        PENDING = "PENDING", "Pending"
        COMPLETED = "COMPLETED", "Completed"
        FAILED = "FAILED", "Failed"

    attachment = models.OneToOneField(
        DocumentAttachment,
        on_delete=models.CASCADE,
        related_name="dlp_scan",
    )
    status = models.CharField(max_length=20, choices=Status.choices, default=Status.PENDING)
    rules = models.JSONField(default=list, blank=True)
    findings = models.JSONField(default=list, blank=True)
    finding_count = models.PositiveIntegerField(default=0)
    scanned_at = models.DateTimeField(auto_now=True)
    scanned_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        null=True,
        blank=True,
        related_name="document_dlp_scans",
    )
    error_message = models.TextField(blank=True)

    class Meta:
        ordering = ["-scanned_at"]

    def __str__(self):
        return f"DLP scan for {self.attachment.original_filename}"


class DocumentSecurityPolicy(models.Model):
    organization = models.OneToOneField(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="document_security_policy",
    )
    watermark_enabled = models.BooleanField(default=True)
    watermark_text = models.CharField(
        max_length=255,
        blank=True,
        default="{organization} | {user} | {filename}",
        help_text="Supports {organization}, {user}, and {filename} placeholders.",
    )
    require_dlp_scan = models.BooleanField(default=False)
    block_download_on_dlp = models.BooleanField(default=True)
    allowed_download_roles = models.JSONField(default=list, blank=True)
    updated_at = models.DateTimeField(auto_now=True)

    def __str__(self):
        return f"Document security for {self.organization}"


class DocumentDuplicateMatch(models.Model):
    class MatchType(models.TextChoices):
        EXACT = "EXACT", "Exact content"
        NEAR = "NEAR", "Near duplicate"

    attachment = models.ForeignKey(
        DocumentAttachment,
        on_delete=models.CASCADE,
        related_name="duplicate_matches",
    )
    matched_attachment = models.ForeignKey(
        DocumentAttachment,
        on_delete=models.CASCADE,
        related_name="matched_by_duplicates",
    )
    match_type = models.CharField(max_length=10, choices=MatchType.choices)
    similarity = models.FloatField(default=0)
    is_confirmed = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-similarity", "-created_at"]
        constraints = [
            models.UniqueConstraint(
                fields=["attachment", "matched_attachment"],
                name="unique_document_duplicate_match",
            ),
        ]
        indexes = [
            models.Index(fields=["attachment", "similarity"]),
            models.Index(fields=["matched_attachment", "similarity"]),
        ]

    def __str__(self):
        return f"{self.attachment.original_filename} ~ {self.matched_attachment.original_filename}"
    @property
    def current_version_number(self):
        latest_version = self.versions.order_by("-version_number").first()

        if latest_version:
            return latest_version.version_number + 1

        return 1

    @property
    def total_versions(self):
        return self.versions.count() + 1


class DocumentRetentionPolicy(models.Model):
    organization = models.OneToOneField(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="document_retention_policy",
    )
    retention_days = models.PositiveIntegerField(default=365)
    quarantine_retention_days = models.PositiveIntegerField(default=30)
    is_active = models.BooleanField(default=True)
    updated_at = models.DateTimeField(auto_now=True)

    def __str__(self):
        return f"Document retention for {self.organization}"
    
    
from django.conf import settings
from django.db import models


class DocumentAttachmentVersion(models.Model):
    attachment = models.ForeignKey(
        "documents.DocumentAttachment",
        on_delete=models.CASCADE,
        related_name="versions",
    )

    version_number = models.PositiveIntegerField()

    file = models.FileField(
        upload_to="document_versions/%Y/%m/%d/",
    )

    original_filename = models.CharField(max_length=255)

    file_type = models.CharField(max_length=50, blank=True)

    file_size = models.PositiveIntegerField(default=0)

    file_sha256 = models.CharField(max_length=64, blank=True, default="", db_index=True)

    extracted_text = models.TextField(blank=True)

    ai_summary = models.TextField(blank=True)

    ai_category = models.CharField(max_length=100, blank=True)

    ai_extracted_data = models.JSONField(default=dict, blank=True)
    ocr_used = models.BooleanField(default=False)

    ocr_confidence = models.FloatField(
        blank=True,
        null=True,
    )

    ocr_status = models.CharField(
        max_length=30,
        default="NOT_REQUIRED",
        choices=[
            ("NOT_REQUIRED", "Not Required"),
            ("PENDING", "Pending"),
            ("SUCCESS", "Success"),
            ("LOW_CONFIDENCE", "Low Confidence"),
            ("FAILED", "Failed"),
            ("MANUAL_CORRECTED", "Manual Corrected"),
        ],
    )

    manual_corrected_text = models.TextField(blank=True)

    manual_corrected_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="manual_corrected_document_versions",
        blank=True,
        null=True,
    )

    manual_corrected_at = models.DateTimeField(blank=True, null=True)
    risk_level = models.CharField(max_length=20, blank=True)

    risk_notes = models.TextField(blank=True)

    processing_error = models.TextField(blank=True)

    ai_processed = models.BooleanField(default=False)

    virus_scan_status = models.CharField(
        max_length=20,
        choices=VirusScanStatus.choices,
        default=VirusScanStatus.PENDING,
        db_index=True,
    )

    virus_scan_message = models.TextField(blank=True)

    virus_scanned_at = models.DateTimeField(blank=True, null=True)

    replaced_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="document_versions_created",
        blank=True,
        null=True,
    )

    change_note = models.TextField(blank=True)

    is_current_snapshot = models.BooleanField(
        default=False,
        help_text="True when this row was created from the active attachment before replacement.",
    )

    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-version_number"]
        unique_together = ["attachment", "version_number"]
        indexes = [
            models.Index(fields=["attachment", "version_number"]),
            models.Index(fields=["created_at"]),
            models.Index(fields=["replaced_by"]),
        ]

    def __str__(self):
        return f"{self.attachment.original_filename} - v{self.version_number}"

    @property
    def file_size_mb(self):
        if not self.file_size:
            return "0.00"

        return f"{self.file_size / (1024 * 1024):.2f}"

    @property
    def display_file_type(self):
        return self.file_type.upper() if self.file_type else "UNKNOWN"
    
    
class DocumentAIProcessingHistory(models.Model):
    attachment = models.ForeignKey(
        "documents.DocumentAttachment",
        on_delete=models.CASCADE,
        related_name="ai_processing_history",
    )

    version = models.ForeignKey(
        "documents.DocumentAttachmentVersion",
        on_delete=models.SET_NULL,
        related_name="ai_processing_history",
        blank=True,
        null=True,
        help_text="Optional version reference if AI was run against a historical version.",
    )

    processed_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="document_ai_processing_runs",
        blank=True,
        null=True,
    )

    source_text = models.TextField(
        blank=True,
        help_text="Text that was sent to AI service.",
    )

    source_text_type = models.CharField(
        max_length=40,
        default="EXTRACTED_TEXT",
        choices=[
            ("EXTRACTED_TEXT", "Extracted Text"),
            ("OCR_TEXT", "OCR Text"),
            ("MANUAL_CORRECTED_TEXT", "Manual Corrected Text"),
            ("VERSION_TEXT", "Version Text"),
        ],
    )

    ai_summary = models.TextField(blank=True)

    ai_category = models.CharField(max_length=100, blank=True)

    ai_extracted_data = models.JSONField(default=dict, blank=True)

    risk_level = models.CharField(max_length=20, blank=True)

    risk_notes = models.TextField(blank=True)

    success = models.BooleanField(default=False)

    error_message = models.TextField(blank=True)

    processing_time_ms = models.PositiveIntegerField(default=0)

    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["attachment", "created_at"]),
            models.Index(fields=["version", "created_at"]),
            models.Index(fields=["processed_by", "created_at"]),
            models.Index(fields=["success"]),
            models.Index(fields=["source_text_type"]),
        ]

    def __str__(self):
        return f"{self.attachment.original_filename} AI Run - {self.created_at}"


class AIPromptTemplate(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="ai_prompt_templates",
    )
    name = models.CharField(max_length=120)
    version = models.PositiveIntegerField(default=1)
    system_prompt = models.TextField()
    is_active = models.BooleanField(default=False)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_ai_prompts",
        null=True,
        blank=True,
    )
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["name", "-version"]
        constraints = [
            models.UniqueConstraint(
                fields=["organization", "name", "version"],
                name="unique_ai_prompt_version",
            ),
        ]

    def __str__(self):
        return f"{self.name} v{self.version}"


class AIModelConfig(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="ai_model_configs",
    )
    provider = models.CharField(max_length=60, default="docflow")
    model_name = models.CharField(max_length=120)
    prompt = models.ForeignKey(
        AIPromptTemplate,
        on_delete=models.SET_NULL,
        related_name="model_configs",
        null=True,
        blank=True,
    )
    temperature = models.FloatField(default=0)
    is_active = models.BooleanField(default=False)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_ai_model_configs",
        null=True,
        blank=True,
    )
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["organization", "is_active"]),
            models.Index(fields=["provider", "model_name"]),
        ]

    def __str__(self):
        return f"{self.provider}/{self.model_name}"


class AIEvaluationRun(models.Model):
    class Status(models.TextChoices):
        SUCCEEDED = "SUCCEEDED", "Succeeded"
        FAILED = "FAILED", "Failed"
        REVIEWED = "REVIEWED", "Reviewed"

    attachment = models.ForeignKey(
        DocumentAttachment,
        on_delete=models.CASCADE,
        related_name="ai_evaluations",
    )
    model_config = models.ForeignKey(
        AIModelConfig,
        on_delete=models.SET_NULL,
        related_name="evaluations",
        null=True,
        blank=True,
    )
    prompt = models.ForeignKey(
        AIPromptTemplate,
        on_delete=models.SET_NULL,
        related_name="evaluations",
        null=True,
        blank=True,
    )
    model_version = models.CharField(max_length=120, blank=True)
    prompt_version = models.CharField(max_length=120, blank=True)
    input_sha256 = models.CharField(max_length=64, db_index=True)
    output_snapshot = models.JSONField(default=dict, blank=True)
    status = models.CharField(max_length=20, choices=Status.choices)
    score = models.FloatField(null=True, blank=True)
    reviewer = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="reviewed_ai_evaluations",
        null=True,
        blank=True,
    )
    feedback = models.TextField(blank=True)
    feedback_label = models.CharField(max_length=40, blank=True)
    expected_category = models.CharField(max_length=100, blank=True)
    expected_risk_level = models.CharField(max_length=20, blank=True)
    is_correct = models.BooleanField(null=True, blank=True)
    reviewed_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["attachment", "created_at"]),
            models.Index(fields=["status", "created_at"]),
            models.Index(fields=["model_version", "reviewed_at"]),
        ]


class AIModelDriftSnapshot(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="ai_drift_snapshots",
    )
    model_version = models.CharField(max_length=120)
    window_start = models.DateTimeField(null=True, blank=True)
    window_end = models.DateTimeField(null=True, blank=True)
    evaluation_count = models.PositiveIntegerField(default=0)
    reviewed_count = models.PositiveIntegerField(default=0)
    disagreement_count = models.PositiveIntegerField(default=0)
    disagreement_rate = models.FloatField(default=0)
    average_score = models.FloatField(null=True, blank=True)
    computed_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-computed_at"]
        indexes = [
            models.Index(fields=["organization", "model_version", "computed_at"]),
        ]

    def __str__(self):
        return f"AI drift {self.model_version} - {self.organization}"
