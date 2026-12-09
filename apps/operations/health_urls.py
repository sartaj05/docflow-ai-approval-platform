from django.urls import path

from apps.operations.health_views import deep_health_view, liveness_view, metrics_view, readiness_view


urlpatterns = [
    path("live/", liveness_view, name="health-live"),
    path("ready/", readiness_view, name="health-ready"),
    path("metrics/", metrics_view, name="health-metrics"),
    path("deep/", deep_health_view, name="health-deep"),
]
