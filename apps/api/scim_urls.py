from django.urls import path

from apps.api.scim_views import SCIMUserDetailView, SCIMUserListView


urlpatterns = [
    path("v2/organizations/<int:organization_id>/Users", SCIMUserListView.as_view(), name="scim-users"),
    path("v2/organizations/<int:organization_id>/Users/<int:user_id>", SCIMUserDetailView.as_view(), name="scim-user-detail"),
]
