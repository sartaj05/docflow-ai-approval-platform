from django.conf import settings
from django.db import models


class SavedSearchFilter(models.Model):
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="saved_search_filters",
    )
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="saved_search_filters",
    )
    name = models.CharField(max_length=100)
    filters = models.JSONField(default=dict)
    is_shared = models.BooleanField(default=False)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        unique_together = [("user", "organization", "name")]
        indexes = [
            models.Index(fields=["user", "organization"]),
            models.Index(fields=["organization", "is_shared"]),
        ]

    def __str__(self):
        return f"{self.name} - {self.user}"


class SemanticDocumentIndex(models.Model):
    attachment = models.OneToOneField(
        "documents.DocumentAttachment",
        on_delete=models.CASCADE,
        related_name="semantic_index",
    )
    tokens = models.JSONField(default=list, blank=True)
    source_hash = models.CharField(max_length=64, blank=True, db_index=True)
    indexed_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-indexed_at"]

    def __str__(self):
        return f"Semantic index for attachment {self.attachment_id}"


class SearchAlert(models.Model):
    class Frequency(models.TextChoices):
        HOURLY = "HOURLY", "Hourly"
        DAILY = "DAILY", "Daily"

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="search_alerts",
    )
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="search_alerts",
    )
    name = models.CharField(max_length=100)
    query = models.CharField(max_length=255)
    filters = models.JSONField(default=dict, blank=True)
    frequency = models.CharField(max_length=20, choices=Frequency.choices, default=Frequency.DAILY)
    is_active = models.BooleanField(default=True)
    last_match_ids = models.JSONField(default=list, blank=True)
    last_run_at = models.DateTimeField(null=True, blank=True)
    last_notified_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        constraints = [
            models.UniqueConstraint(
                fields=["user", "organization", "name"],
                name="unique_search_alert_name",
            ),
        ]
        indexes = [
            models.Index(fields=["organization", "is_active"]),
            models.Index(fields=["user", "is_active"]),
        ]

    def __str__(self):
        return f"{self.name} - {self.user}"
