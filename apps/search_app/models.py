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
