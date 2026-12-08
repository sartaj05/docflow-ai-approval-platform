from django.urls import path

from apps.operations.views import OperationalAlertEventView, OperationalAlertRuleView


urlpatterns = [
    path("alerts/rules/", OperationalAlertRuleView.as_view(), name="operational-alert-rules"),
    path("alerts/events/", OperationalAlertEventView.as_view(), name="operational-alert-events"),
]
