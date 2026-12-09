from django.urls import path

from apps.api.notification_views import (
    NotificationListView,
    NotificationMarkAllReadView,
    NotificationMarkReadView,
    NotificationPreferencesView,
    NotificationRoutingView,
    NotificationUpdatesView,
    PushDeviceView,
)


urlpatterns = [
    path("notifications/", NotificationListView.as_view(), name="notification-list"),
    path("notifications/updates/", NotificationUpdatesView.as_view(), name="notification-updates"),
    path(
        "notifications/<int:notification_pk>/read/",
        NotificationMarkReadView.as_view(),
        name="notification-read",
    ),
    path(
        "notifications/read-all/",
        NotificationMarkAllReadView.as_view(),
        name="notification-read-all",
    ),
    path(
        "notifications/preferences/",
        NotificationPreferencesView.as_view(),
        name="notification-preferences",
    ),
    path(
        "notifications/routing/",
        NotificationRoutingView.as_view(),
        name="notification-routing",
    ),
    path(
        "notifications/push-devices/",
        PushDeviceView.as_view(),
        name="notification-push-devices",
    ),
]
