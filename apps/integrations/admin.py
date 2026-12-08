from django.contrib import admin

from apps.integrations.models import WebhookDelivery, WebhookEndpoint


@admin.register(WebhookEndpoint)
class WebhookEndpointAdmin(admin.ModelAdmin):
    list_display = ["name", "organization", "url", "is_active", "last_delivery_at", "created_at"]
    list_filter = ["organization", "is_active", "created_at"]
    search_fields = ["name", "url", "organization__name"]
    readonly_fields = ["last_delivery_at", "created_at", "updated_at"]
    autocomplete_fields = ["organization", "created_by"]


@admin.register(WebhookDelivery)
class WebhookDeliveryAdmin(admin.ModelAdmin):
    list_display = ["event_type", "endpoint", "status", "attempt_count", "response_status", "created_at", "delivered_at"]
    list_filter = ["event_type", "status", "created_at"]
    search_fields = ["event_id", "event_type", "endpoint__name", "error_message"]
    readonly_fields = ["event_id", "created_at", "updated_at", "delivered_at"]
    autocomplete_fields = ["endpoint"]
