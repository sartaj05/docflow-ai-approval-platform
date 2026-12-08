import hashlib
import json

from django.conf import settings
from django.db import models


class AuditAction(models.TextChoices):
    CREATED = "CREATED", "Created"
    UPDATED = "UPDATED", "Updated"
    DELETED = "DELETED", "Deleted"
    SUBMITTED = "SUBMITTED", "Submitted"
    CANCELLED = "CANCELLED", "Cancelled"
    APPROVED = "APPROVED", "Approved"
    REJECTED = "REJECTED", "Rejected"
    COMMENTED = "COMMENTED", "Commented"
    UPLOADED = "UPLOADED", "Uploaded"
    DOWNLOADED = "DOWNLOADED", "Downloaded"
    LOGIN = "LOGIN", "Login"
    LOGOUT = "LOGOUT", "Logout"
    AI_PROCESSED = "AI_PROCESSED", "AI Processed"
    PDF_GENERATED = "PDF_GENERATED", "PDF Generated"
    STATUS_CHANGED = "STATUS_CHANGED", "Status Changed"
    EXPORTED = "EXPORTED", "Exported"
    PRINTED = "PRINTED", "Printed"


class AuditLog(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.SET_NULL,
        related_name="audit_logs",
        blank=True,
        null=True,
    )

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="audit_logs",
        blank=True,
        null=True,
    )

    action = models.CharField(
        max_length=40,
        choices=AuditAction.choices,
    )

    model_name = models.CharField(max_length=100)

    object_id = models.CharField(max_length=100, blank=True)

    message = models.TextField()

    ip_address = models.GenericIPAddressField(blank=True, null=True)

    user_agent = models.TextField(blank=True)

    extra_data = models.JSONField(default=dict, blank=True)

    previous_hash = models.CharField(max_length=64, blank=True, default="", editable=False)

    event_hash = models.CharField(max_length=64, blank=True, default="", editable=False)

    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["organization", "created_at"]),
            models.Index(fields=["user", "created_at"]),
            models.Index(fields=["action"]),
            models.Index(fields=["model_name"]),
            models.Index(fields=["object_id"]),
            models.Index(fields=["created_at"]),
        ]

    def __str__(self):
        return f"{self.get_action_display()} - {self.model_name} - {self.created_at}"

    def hash_payload(self):
        return {
            "organization_id": self.organization_id,
            "user_id": self.user_id,
            "action": self.action,
            "model_name": self.model_name,
            "object_id": self.object_id,
            "message": self.message,
            "ip_address": self.ip_address,
            "user_agent": self.user_agent,
            "extra_data": self.extra_data,
            "previous_hash": self.previous_hash,
            "created_at": self.created_at.isoformat() if self.created_at else None,
        }

    def calculate_hash(self):
        canonical = json.dumps(
            self.hash_payload(),
            sort_keys=True,
            separators=(",", ":"),
            default=str,
        ).encode("utf-8")
        return hashlib.sha256(canonical).hexdigest()

    def save(self, *args, **kwargs):
        is_new = self._state.adding
        if is_new and not self.previous_hash:
            previous = (
                type(self).objects.filter(organization_id=self.organization_id)
                .exclude(event_hash="")
                .order_by("-created_at", "-pk")
                .first()
            )
            self.previous_hash = previous.event_hash if previous else ""
        super().save(*args, **kwargs)
        if is_new and not self.event_hash:
            self.event_hash = self.calculate_hash()
            super().save(update_fields=["event_hash"])


def verify_audit_chain(queryset):
    """Return the first broken entry, or None when the chain is intact."""

    previous_hash = ""
    previous_organization = object()
    for entry in queryset.order_by("organization_id", "created_at", "pk"):
        if entry.organization_id != previous_organization:
            previous_hash = ""
            previous_organization = entry.organization_id
        if not entry.event_hash or entry.previous_hash != previous_hash:
            return entry
        if entry.calculate_hash() != entry.event_hash:
            return entry
        previous_hash = entry.event_hash
    return None
