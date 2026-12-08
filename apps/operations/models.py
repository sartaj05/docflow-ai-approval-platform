from django.conf import settings
from django.db import models


class OperationalMetric(models.TextChoices):
    FAILED_DOCUMENTS = "FAILED_DOCUMENTS", "Failed document processing"
    OVERDUE_APPROVALS = "OVERDUE_APPROVALS", "Overdue approvals"
    AI_REVIEW_BACKLOG = "AI_REVIEW_BACKLOG", "AI review backlog"


class OperationalAlertRule(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="operational_alert_rules",
    )
    name = models.CharField(max_length=150)
    metric = models.CharField(max_length=40, choices=OperationalMetric.choices)
    threshold = models.PositiveIntegerField(default=1)
    cooldown_minutes = models.PositiveIntegerField(default=60)
    is_active = models.BooleanField(default=True)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_operational_alert_rules",
        blank=True,
        null=True,
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        unique_together = [("organization", "name")]


class OperationalAlertEvent(models.Model):
    rule = models.ForeignKey(
        OperationalAlertRule,
        on_delete=models.CASCADE,
        related_name="events",
    )
    measured_value = models.PositiveIntegerField()
    message = models.TextField()
    triggered_at = models.DateTimeField(auto_now_add=True)
    acknowledged_at = models.DateTimeField(blank=True, null=True)

    class Meta:
        ordering = ["-triggered_at"]
        indexes = [
            models.Index(fields=["rule", "triggered_at"]),
            models.Index(fields=["acknowledged_at"]),
        ]
