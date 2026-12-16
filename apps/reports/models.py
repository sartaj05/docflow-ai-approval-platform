import secrets

from django.conf import settings
from django.db import models
from django.utils import timezone

import secrets
import uuid

from django.conf import settings
from django.db import models
from django.utils import timezone
from apps.integrations.crypto import decrypt_secret, encrypt_secret
class RequestShareLink(models.Model):
    document_request = models.ForeignKey(
        "approvals.DocumentRequest",
        on_delete=models.CASCADE,
        related_name="share_links",
    )

    token = models.CharField(
        max_length=128,
        unique=True,
        db_index=True,
    )

    title = models.CharField(
        max_length=150,
        default="Public Share Link",
    )

    allow_summary_view = models.BooleanField(default=True)

    allow_archive_download = models.BooleanField(default=False)

    expires_at = models.DateTimeField()

    is_active = models.BooleanField(default=True)

    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_request_share_links",
        blank=True,
        null=True,
    )

    revoked_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="revoked_request_share_links",
        blank=True,
        null=True,
    )

    revoked_at = models.DateTimeField(blank=True, null=True)

    last_accessed_at = models.DateTimeField(blank=True, null=True)

    access_count = models.PositiveIntegerField(default=0)

    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["token"]),
            models.Index(fields=["document_request", "is_active"]),
            models.Index(fields=["expires_at"]),
            models.Index(fields=["created_at"]),
        ]

    def __str__(self):
        return f"{self.document_request.request_number} - {self.title}"

    def save(self, *args, **kwargs):
        if not self.token:
            self.token = self.generate_token()

        super().save(*args, **kwargs)

    @staticmethod
    def generate_token():
        return secrets.token_urlsafe(48)

    @property
    def is_expired(self):
        return timezone.now() > self.expires_at

    @property
    def is_valid(self):
        return self.is_active and not self.is_expired

    def mark_accessed(self):
        self.access_count += 1
        self.last_accessed_at = timezone.now()
        self.save(
            update_fields=[
                "access_count",
                "last_accessed_at",
            ]
        )

    def revoke(self, user=None):
        self.is_active = False
        self.revoked_by = user
        self.revoked_at = timezone.now()
        self.save(
            update_fields=[
                "is_active",
                "revoked_by",
                "revoked_at",
            ]
        )
        
import uuid

from django.conf import settings
from django.db import models
from django.utils import timezone

class ApprovalCertificateSignature(models.Model):
    document_request = models.OneToOneField(
        "approvals.DocumentRequest",
        on_delete=models.CASCADE,
        related_name="certificate_signature",
    )

    certificate_uuid = models.UUIDField(
        default=uuid.uuid4,
        unique=True,
        editable=False,
        db_index=True,
    )

    signed_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="signed_approval_certificates",
        blank=True,
        null=True,
    )

    signed_by_name = models.CharField(
        max_length=150,
        blank=True,
        help_text="Snapshot of signer name at signing time.",
    )

    signed_by_role = models.CharField(
        max_length=100,
        blank=True,
        help_text="Snapshot of signer role/designation at signing time.",
    )

    organization_name = models.CharField(
        max_length=180,
        blank=True,
        help_text="Snapshot of organization name at signing time.",
    )

    certificate_hash = models.CharField(
        max_length=128,
        blank=True,
        db_index=True,
        help_text="SHA-256 hash generated from certificate metadata.",
    )

    verification_code = models.CharField(
        max_length=40,
        unique=True,
        db_index=True,
        help_text="Short verification code for public verification.",
    )

    verification_url = models.CharField(
        max_length=500,
        blank=True,
    )

    signed_at = models.DateTimeField(
        default=timezone.now,
    )

    ip_address = models.GenericIPAddressField(
        blank=True,
        null=True,
    )

    user_agent = models.TextField(blank=True)

    is_valid = models.BooleanField(default=True)

    invalidated_at = models.DateTimeField(blank=True, null=True)

    invalidated_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="invalidated_approval_certificates",
        blank=True,
        null=True,
    )

    invalidation_reason = models.TextField(blank=True)

    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-signed_at"]
        indexes = [
            models.Index(fields=["certificate_uuid"]),
            models.Index(fields=["verification_code"]),
            models.Index(fields=["certificate_hash"]),
            models.Index(fields=["signed_at"]),
            models.Index(fields=["is_valid"]),
        ]

    def __str__(self):
        return f"{self.document_request.request_number} - {self.verification_code}"

    def invalidate(self, user=None, reason=""):
        self.is_valid = False
        self.invalidated_at = timezone.now()
        self.invalidated_by = user
        self.invalidation_reason = reason
        self.save(
            update_fields=[
                "is_valid",
                "invalidated_at",
                "invalidated_by",
                "invalidation_reason",
            ]
        )


class ElectronicSignatureStatus(models.TextChoices):
    PENDING = "PENDING", "Pending signer"
    SIGNED = "SIGNED", "Signed"
    DECLINED = "DECLINED", "Declined"
    EXPIRED = "EXPIRED", "Expired"


class ElectronicSignatureRequest(models.Model):
    document_request = models.OneToOneField(
        "approvals.DocumentRequest",
        on_delete=models.CASCADE,
        related_name="electronic_signature_request",
    )
    signer = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.PROTECT,
        related_name="electronic_signature_requests",
    )
    requested_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_electronic_signature_requests",
        null=True,
        blank=True,
    )
    status = models.CharField(
        max_length=20,
        choices=ElectronicSignatureStatus.choices,
        default=ElectronicSignatureStatus.PENDING,
        db_index=True,
    )
    consent_text = models.TextField(blank=True)
    decline_reason = models.TextField(blank=True)
    signature_hash = models.CharField(max_length=64, blank=True, db_index=True)
    requested_at = models.DateTimeField(auto_now_add=True)
    signed_at = models.DateTimeField(blank=True, null=True)
    expires_at = models.DateTimeField(blank=True, null=True)
    ip_address = models.GenericIPAddressField(blank=True, null=True)
    user_agent = models.TextField(blank=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-requested_at"]
        indexes = [
            models.Index(fields=["signer", "status"]),
            models.Index(fields=["expires_at"]),
        ]

    def __str__(self):
        return f"{self.document_request.request_number} - {self.get_status_display()}"


class SignatureProviderConfig(models.Model):
    class Provider(models.TextChoices):
        DOCUSIGN = "DOCUSIGN", "DocuSign"
        ADOBE_SIGN = "ADOBE_SIGN", "Adobe Sign"

    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="signature_provider_configs",
    )
    provider = models.CharField(max_length=20, choices=Provider.choices)
    name = models.CharField(max_length=120)
    api_base_url = models.URLField(max_length=500)
    account_id = models.CharField(max_length=255, blank=True)
    access_token = models.CharField(max_length=1000)
    is_active = models.BooleanField(default=True)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_signature_provider_configs",
        null=True,
        blank=True,
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["provider", "name"]
        constraints = [
            models.UniqueConstraint(
                fields=["organization", "provider", "name"],
                name="unique_signature_provider_config",
            ),
        ]

    def save(self, *args, **kwargs):
        self.access_token = encrypt_secret(self.access_token)
        super().save(*args, **kwargs)

    def get_access_token(self):
        return decrypt_secret(self.access_token)


class ExternalSignatureEnvelope(models.Model):
    class Status(models.TextChoices):
        CREATED = "CREATED", "Created"
        SENT = "SENT", "Sent"
        SIGNED = "SIGNED", "Signed"
        DECLINED = "DECLINED", "Declined"
        EXPIRED = "EXPIRED", "Expired"
        FAILED = "FAILED", "Failed"

    signature_request = models.OneToOneField(
        ElectronicSignatureRequest,
        on_delete=models.CASCADE,
        related_name="external_envelope",
    )
    provider_config = models.ForeignKey(
        SignatureProviderConfig,
        on_delete=models.PROTECT,
        related_name="envelopes",
    )
    external_id = models.CharField(max_length=255, blank=True, db_index=True)
    status = models.CharField(max_length=20, choices=Status.choices, default=Status.CREATED)
    signing_url = models.URLField(max_length=1000, blank=True)
    last_error = models.TextField(blank=True)
    sent_at = models.DateTimeField(null=True, blank=True)
    signed_at = models.DateTimeField(null=True, blank=True)
    last_synced_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["provider_config", "status"]),
            models.Index(fields=["external_id"]),
        ]


class ScheduledReport(models.Model):
    class ReportType(models.TextChoices):
        REQUESTS = "REQUESTS", "Approval requests"
        ANALYTICS = "ANALYTICS", "Approval analytics"

    class Frequency(models.TextChoices):
        DAILY = "DAILY", "Daily"
        WEEKLY = "WEEKLY", "Weekly"
        MONTHLY = "MONTHLY", "Monthly"

    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="scheduled_reports",
    )
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_scheduled_reports",
        null=True,
        blank=True,
    )
    name = models.CharField(max_length=150)
    report_type = models.CharField(
        max_length=20,
        choices=ReportType.choices,
        default=ReportType.REQUESTS,
    )
    frequency = models.CharField(
        max_length=20,
        choices=Frequency.choices,
        default=Frequency.WEEKLY,
    )
    recipient_emails = models.JSONField(default=list)
    filters = models.JSONField(default=dict, blank=True)
    next_run_at = models.DateTimeField(default=timezone.now)
    last_run_at = models.DateTimeField(null=True, blank=True)
    last_status = models.CharField(max_length=20, blank=True)
    last_error = models.TextField(blank=True)
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["next_run_at", "name"]
        indexes = [
            models.Index(fields=["organization", "is_active", "next_run_at"]),
            models.Index(fields=["last_status"]),
        ]

    def __str__(self):
        return f"{self.name} - {self.organization.name}"


class ScheduledReportExecution(models.Model):
    class Status(models.TextChoices):
        RUNNING = "RUNNING", "Running"
        SENT = "SENT", "Sent"
        FAILED = "FAILED", "Failed"

    schedule = models.ForeignKey(
        ScheduledReport,
        on_delete=models.CASCADE,
        related_name="executions",
    )
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="scheduled_report_executions",
    )
    status = models.CharField(
        max_length=20,
        choices=Status.choices,
        default=Status.RUNNING,
        db_index=True,
    )
    filename = models.CharField(max_length=255, blank=True)
    file_size = models.PositiveIntegerField(default=0)
    file_sha256 = models.CharField(max_length=64, blank=True, default="")
    recipient_count = models.PositiveIntegerField(default=0)
    error_message = models.TextField(blank=True)
    started_at = models.DateTimeField(default=timezone.now)
    completed_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-started_at", "-pk"]
        indexes = [
            models.Index(fields=["schedule", "started_at"]),
            models.Index(fields=["organization", "status", "started_at"]),
        ]

    def __str__(self):
        return f"{self.schedule.name} - {self.status} - {self.started_at}"


class ReportDownloadLog(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="report_downloads",
    )
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="report_downloads",
        null=True,
        blank=True,
    )
    scheduled_report = models.ForeignKey(
        ScheduledReport,
        on_delete=models.SET_NULL,
        related_name="download_logs",
        null=True,
        blank=True,
    )
    report_type = models.CharField(max_length=40)
    filename = models.CharField(max_length=255)
    filters = models.JSONField(default=dict, blank=True)
    file_size = models.PositiveIntegerField(default=0)
    file_sha256 = models.CharField(max_length=64, blank=True, default="")
    downloaded_at = models.DateTimeField(default=timezone.now, db_index=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-downloaded_at", "-pk"]
        indexes = [
            models.Index(fields=["organization", "downloaded_at"]),
            models.Index(fields=["report_type", "downloaded_at"]),
        ]

    def __str__(self):
        return f"{self.filename} - {self.downloaded_at}"
