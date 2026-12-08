from django.contrib import admin

# Register your models here.
from django.contrib import admin

from apps.search_app.models import SavedSearchFilter


@admin.register(SavedSearchFilter)
class SavedSearchFilterAdmin(admin.ModelAdmin):
    list_display = ["name", "user", "organization", "is_shared", "updated_at"]
    list_filter = ["organization", "is_shared", "updated_at"]
    search_fields = ["name", "user__username", "organization__name"]
    autocomplete_fields = ["user", "organization"]
