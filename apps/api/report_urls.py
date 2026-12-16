from django.urls import path

from apps.api.report_views import (
    AdvancedAnalyticsCSVView,
    ReportSummaryView,
    RequestReportCSVView,
)
from apps.api.scheduled_report_views import ScheduledReportDetailView, ScheduledReportListView
from apps.api.sla_forecast_view import SLAForecastView
from apps.api.report_history_views import (
    ReportDownloadHistoryView,
    ScheduledReportExecutionHistoryView,
)


urlpatterns = [
    path("reports/summary/", ReportSummaryView.as_view(), name="report-summary"),
    path("reports/requests.csv", RequestReportCSVView.as_view(), name="report-requests-csv"),
    path("reports/analytics.csv", AdvancedAnalyticsCSVView.as_view(), name="report-analytics-csv"),
    path("reports/analytics/sla-forecast/", SLAForecastView.as_view(), name="report-sla-forecast"),
    path("reports/schedules/", ScheduledReportListView.as_view(), name="scheduled-report-list"),
    path("reports/schedules/<int:pk>/", ScheduledReportDetailView.as_view(), name="scheduled-report-detail"),
    path(
        "reports/schedules/<int:schedule_pk>/executions/",
        ScheduledReportExecutionHistoryView.as_view(),
        name="scheduled-report-execution-history",
    ),
    path(
        "reports/download-history/",
        ReportDownloadHistoryView.as_view(),
        name="report-download-history",
    ),
]
