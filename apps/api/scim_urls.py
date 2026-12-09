from django.urls import path

from apps.api.scim_views import (
    SCIMGroupDetailView,
    SCIMGroupListView,
    SCIMUserDetailView,
    SCIMUserListView,
)


urlpatterns = [
    path("v2/organizations/<int:organization_id>/Users", SCIMUserListView.as_view(), name="scim-users"),
    path("v2/organizations/<int:organization_id>/Users/<int:user_id>", SCIMUserDetailView.as_view(), name="scim-user-detail"),
    path("v2/organizations/<int:organization_id>/Groups", SCIMGroupListView.as_view(), name="scim-groups"),
    path("v2/organizations/<int:organization_id>/Groups/<int:group_id>", SCIMGroupDetailView.as_view(), name="scim-group-detail"),
]
