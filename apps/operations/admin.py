from django.contrib import admin

from apps.operations.models import OperationalAlertEvent, OperationalAlertRule


@admin.register(OperationalAlertRule)
class OperationalAlertRuleAdmin(admin.ModelAdmin):
    list_display = ["name", "organization", "metric", "threshold", "cooldown_minutes", "is_active"]
    list_filter = ["organization", "metric", "is_active"]
    search_fields = ["name", "organization__name"]
    autocomplete_fields = ["organization", "created_by"]


@admin.register(OperationalAlertEvent)
class OperationalAlertEventAdmin(admin.ModelAdmin):
    list_display = ["rule", "measured_value", "triggered_at", "acknowledged_at"]
    list_filter = ["rule__organization", "triggered_at", "acknowledged_at"]
    search_fields = ["rule__name", "message"]
    readonly_fields = ["rule", "measured_value", "message", "triggered_at"]
