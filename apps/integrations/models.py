import uuid

from django.conf import settings
from django.db import models

from apps.integrations.crypto import decrypt_secret, encrypt_secret


class WebhookEvent(models.TextChoices):
    REQUEST_SUBMITTED = "request.submitted", "Request submitted"
    REQUEST_CANCELLED = "request.cancelled", "Request cancelled"
    REQUEST_APPROVED = "request.approved", "Request approved"
    REQUEST_REJECTED = "request.rejected", "Request rejected"
    REQUEST_OVERDUE = "request.overdue", "Request overdue"


class WebhookEndpoint(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="webhook_endpoints",
    )
    name = models.CharField(max_length=150)
    url = models.URLField(max_length=500)
    secret = models.CharField(max_length=255)
    events = models.JSONField(default=list, blank=True)
    is_active = models.BooleanField(default=True)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_webhook_endpoints",
        blank=True,
        null=True,
    )
    last_delivery_at = models.DateTimeField(blank=True, null=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        unique_together = ["organization", "name"]
        indexes = [
            models.Index(fields=["organization", "is_active"]),
            models.Index(fields=["url"]),
        ]

    def __str__(self):
        return f"{self.name} - {self.organization.name}"

    def save(self, *args, **kwargs):
        self.secret = encrypt_secret(self.secret)
        super().save(*args, **kwargs)

    def get_decrypted_secret(self):
        return decrypt_secret(self.secret)

    def subscribes_to(self, event_type):
        return not self.events or event_type in self.events


class WebhookDeliveryStatus(models.TextChoices):
    PENDING = "PENDING", "Pending"
    RETRYING = "RETRYING", "Retrying"
    SENT = "SENT", "Sent"
    FAILED = "FAILED", "Failed"
    SKIPPED = "SKIPPED", "Skipped"


class WebhookDelivery(models.Model):
    endpoint = models.ForeignKey(
        WebhookEndpoint,
        on_delete=models.SET_NULL,
        related_name="deliveries",
        blank=True,
        null=True,
    )
    event_id = models.UUIDField(default=uuid.uuid4, unique=True, editable=False)
    idempotency_key = models.CharField(
        max_length=255,
        unique=True,
        default=uuid.uuid4,
        editable=False,
    )
    replayed_from = models.ForeignKey(
        "self",
        on_delete=models.SET_NULL,
        related_name="replays",
        blank=True,
        null=True,
    )
    event_type = models.CharField(max_length=80)
    payload = models.JSONField(default=dict)
    status = models.CharField(
        max_length=20,
        choices=WebhookDeliveryStatus.choices,
        default=WebhookDeliveryStatus.PENDING,
    )
    attempt_count = models.PositiveIntegerField(default=0)
    response_status = models.PositiveIntegerField(blank=True, null=True)
    response_body = models.TextField(blank=True)
    error_message = models.TextField(blank=True)
    next_retry_at = models.DateTimeField(blank=True, null=True)
    delivered_at = models.DateTimeField(blank=True, null=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["event_type", "status"]),
            models.Index(fields=["status", "created_at"]),
            models.Index(fields=["endpoint", "created_at"]),
        ]

    def __str__(self):
        return f"{self.event_type} - {self.status} - {self.event_id}"


class CloudStorageProvider(models.TextChoices):
    GOOGLE_DRIVE = "GOOGLE_DRIVE", "Google Drive"
    ONEDRIVE = "ONEDRIVE", "OneDrive"
    SHAREPOINT = "SHAREPOINT", "SharePoint"


class CloudStorageConnection(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization", on_delete=models.CASCADE,
        related_name="cloud_storage_connections",
    )
    name = models.CharField(max_length=150)
    provider = models.CharField(max_length=20, choices=CloudStorageProvider.choices)
    access_token = models.CharField(max_length=4096)
    refresh_token = models.CharField(max_length=4096, blank=True, default="")
    root_folder_id = models.CharField(max_length=255, blank=True, default="")
    site_id = models.CharField(max_length=255, blank=True, default="")
    drive_id = models.CharField(max_length=255, blank=True, default="")
    is_active = models.BooleanField(default=True)
    last_synced_at = models.DateTimeField(null=True, blank=True)
    last_sync_status = models.CharField(max_length=20, blank=True)
    last_sync_error = models.TextField(blank=True)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.SET_NULL,
        related_name="created_cloud_storage_connections", null=True, blank=True,
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        constraints = [models.UniqueConstraint(fields=["organization", "name"], name="integrations_cloud_org_name_uniq")]
        indexes = [models.Index(fields=["organization", "provider", "is_active"])]

    def save(self, *args, **kwargs):
        self.access_token = encrypt_secret(self.access_token)
        self.refresh_token = encrypt_secret(self.refresh_token)
        super().save(*args, **kwargs)

    def get_access_token(self):
        return decrypt_secret(self.access_token)


class CloudStorageSyncItem(models.Model):
    connection = models.ForeignKey(
        CloudStorageConnection, on_delete=models.CASCADE, related_name="items",
    )
    external_id = models.CharField(max_length=500)
    name = models.CharField(max_length=255)
    mime_type = models.CharField(max_length=255, blank=True)
    remote_url = models.URLField(max_length=1000, blank=True)
    checksum = models.CharField(max_length=255, blank=True)
    size = models.PositiveBigIntegerField(null=True, blank=True)
    modified_at = models.DateTimeField(null=True, blank=True)
    is_available = models.BooleanField(default=True)
    last_seen_at = models.DateTimeField(auto_now=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["name"]
        constraints = [models.UniqueConstraint(fields=["connection", "external_id"], name="integrations_cloud_item_uniq")]
        indexes = [models.Index(fields=["connection", "is_available"])]


class ChatNotificationProvider(models.TextChoices):
    SLACK = "SLACK", "Slack"
    TEAMS = "TEAMS", "Microsoft Teams"


class ChatNotificationChannel(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization", on_delete=models.CASCADE,
        related_name="chat_notification_channels",
    )
    name = models.CharField(max_length=150)
    provider = models.CharField(max_length=10, choices=ChatNotificationProvider.choices)
    webhook_url = models.CharField(max_length=2048)
    events = models.JSONField(default=list, blank=True)
    is_active = models.BooleanField(default=True)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.SET_NULL,
        related_name="created_chat_notification_channels", null=True, blank=True,
    )
    last_delivery_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        constraints = [models.UniqueConstraint(fields=["organization", "name"], name="integrations_chat_org_name_uniq")]

    def save(self, *args, **kwargs):
        self.webhook_url = encrypt_secret(self.webhook_url)
        super().save(*args, **kwargs)

    def get_webhook_url(self):
        return decrypt_secret(self.webhook_url)

    def subscribes_to(self, event_type):
        return not self.events or event_type in self.events


class ChatNotificationDeliveryStatus(models.TextChoices):
    PENDING = "PENDING", "Pending"
    SENT = "SENT", "Sent"
    FAILED = "FAILED", "Failed"


class ChatNotificationDelivery(models.Model):
    channel = models.ForeignKey(ChatNotificationChannel, on_delete=models.SET_NULL, null=True, related_name="deliveries")
    event_type = models.CharField(max_length=80)
    idempotency_key = models.CharField(max_length=255, unique=True)
    payload = models.JSONField(default=dict)
    status = models.CharField(max_length=10, choices=ChatNotificationDeliveryStatus.choices, default=ChatNotificationDeliveryStatus.PENDING)
    response_status = models.PositiveIntegerField(null=True, blank=True)
    error_message = models.TextField(blank=True)
    delivered_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [models.Index(fields=["event_type", "status"])]


class AutomationRule(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="automation_rules",
    )
    name = models.CharField(max_length=150)
    event_type = models.CharField(max_length=80)
    conditions = models.JSONField(default=dict, blank=True)
    actions = models.JSONField(default=list, blank=True)
    is_active = models.BooleanField(default=True)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_automation_rules",
        null=True,
        blank=True,
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        constraints = [
            models.UniqueConstraint(
                fields=["organization", "name"],
                name="unique_automation_rule_name",
            ),
        ]
        indexes = [
            models.Index(fields=["organization", "event_type", "is_active"]),
        ]

    def __str__(self):
        return self.name


class AutomationExecution(models.Model):
    class Status(models.TextChoices):
        SUCCEEDED = "SUCCEEDED", "Succeeded"
        FAILED = "FAILED", "Failed"

    rule = models.ForeignKey(
        AutomationRule,
        on_delete=models.CASCADE,
        related_name="executions",
    )
    event_key = models.CharField(max_length=255)
    event_payload = models.JSONField(default=dict, blank=True)
    status = models.CharField(max_length=20, choices=Status.choices)
    result = models.JSONField(default=dict, blank=True)
    error_message = models.TextField(blank=True)
    executed_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-executed_at"]
        constraints = [
            models.UniqueConstraint(
                fields=["rule", "event_key"],
                name="unique_automation_rule_event",
            ),
        ]
        indexes = [
            models.Index(fields=["rule", "executed_at"]),
            models.Index(fields=["status", "executed_at"]),
        ]


class AccountingProvider(models.TextChoices):
    SAP = "SAP", "SAP"
    NETSUITE = "NETSUITE", "Oracle NetSuite"
    QUICKBOOKS = "QUICKBOOKS", "QuickBooks"
    GENERIC = "GENERIC", "Generic ERP"


class AccountingIntegration(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="accounting_integrations",
    )
    name = models.CharField(max_length=150)
    provider = models.CharField(max_length=20, choices=AccountingProvider.choices)
    base_url = models.URLField(max_length=500)
    access_token = models.CharField(max_length=4096)
    account_id = models.CharField(max_length=255, blank=True, default="")
    is_active = models.BooleanField(default=True)
    last_synced_at = models.DateTimeField(null=True, blank=True)
    last_sync_status = models.CharField(max_length=20, blank=True, default="")
    last_sync_error = models.TextField(blank=True, default="")
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_accounting_integrations",
        null=True,
        blank=True,
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        constraints = [
            models.UniqueConstraint(
                fields=["organization", "name"],
                name="unique_accounting_integration_name",
            ),
        ]
        indexes = [
            models.Index(fields=["organization", "provider", "is_active"]),
        ]

    def save(self, *args, **kwargs):
        self.access_token = encrypt_secret(self.access_token)
        super().save(*args, **kwargs)

    def get_access_token(self):
        return decrypt_secret(self.access_token)


class AccountingSyncStatus(models.TextChoices):
    PENDING = "PENDING", "Pending"
    SENT = "SENT", "Sent"
    FAILED = "FAILED", "Failed"


class AccountingSyncJob(models.Model):
    integration = models.ForeignKey(
        AccountingIntegration,
        on_delete=models.CASCADE,
        related_name="sync_jobs",
    )
    document_request = models.ForeignKey(
        "approvals.DocumentRequest",
        on_delete=models.SET_NULL,
        related_name="accounting_sync_jobs",
        null=True,
        blank=True,
    )
    idempotency_key = models.CharField(max_length=255, unique=True)
    external_id = models.CharField(max_length=255, blank=True, default="")
    status = models.CharField(max_length=20, choices=AccountingSyncStatus.choices, default=AccountingSyncStatus.PENDING)
    payload = models.JSONField(default=dict, blank=True)
    response = models.JSONField(default=dict, blank=True)
    error_message = models.TextField(blank=True, default="")
    created_at = models.DateTimeField(auto_now_add=True)
    completed_at = models.DateTimeField(null=True, blank=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["integration", "status", "created_at"]),
            models.Index(fields=["document_request", "created_at"]),
        ]

    def __str__(self):
        return f"{self.integration.name} - {self.idempotency_key}"
