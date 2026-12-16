import csv

from django.http import HttpResponse
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace
from apps.dashboard.services.analytics import (
    build_risk_trends,
    build_sla_analytics,
    build_turnaround_analytics,
)
from apps.reports.services.report_helpers import (
    apply_report_filters,
    build_report_summary,
    can_view_reports,
    export_requests_to_csv,
    get_department_summary,
    get_report_queryset,
    get_risk_summary,
)
from apps.reports.services.history import record_report_download


class ReportAccessMixin:
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get_queryset(self, request):
        if not can_view_reports(request.user):
            return None
        return apply_report_filters(get_report_queryset(request.user), request)


class ReportSummaryView(ReportAccessMixin, APIView):
    def get(self, request):
        queryset = self.get_queryset(request)
        if queryset is None:
            return Response({"detail": "You do not have access to reports."}, status=403)
        return Response({
            "summary": build_report_summary(queryset),
            "departments": list(get_department_summary(queryset)),
            "risk_levels": list(get_risk_summary(queryset)),
            "turnaround": build_turnaround_analytics(queryset),
            "sla": build_sla_analytics(queryset),
            "risk_trends": build_risk_trends(queryset),
        })


class RequestReportCSVView(ReportAccessMixin, APIView):
    def get(self, request):
        queryset = self.get_queryset(request)
        if queryset is None:
            return Response({"detail": "You do not have access to reports."}, status=403)
        response = export_requests_to_csv(queryset)
        record_report_download(
            request,
            response,
            report_type="REQUESTS",
            filename="approval_requests_report.csv",
        )
        return response


class AdvancedAnalyticsCSVView(ReportAccessMixin, APIView):
    def get(self, request):
        queryset = self.get_queryset(request)
        if queryset is None:
            return Response({"detail": "You do not have access to reports."}, status=403)

        turnaround = build_turnaround_analytics(queryset)
        sla = build_sla_analytics(queryset)
        response = HttpResponse(content_type="text/csv")
        response["Content-Disposition"] = 'attachment; filename="approval_analytics.csv"'
        writer = csv.writer(response)
        writer.writerow(["Metric", "Value"])
        writer.writerow(["Completed requests", turnaround["completed_count"]])
        writer.writerow(["Average turnaround hours", turnaround["average_hours"]])
        writer.writerow(["Median turnaround hours", turnaround["median_hours"]])
        writer.writerow(["SLA steps", sla["total_steps"]])
        writer.writerow(["SLA breaches", sla["breached_steps"]])
        writer.writerow(["SLA breach rate", sla["breach_rate"]])
        writer.writerow([])
        writer.writerow([
            "Department",
            "Total SLA Steps",
            "SLA Breaches",
            "Pending Breaches",
            "Escalated Steps",
        ])
        for row in sla["department_rows"]:
            writer.writerow([
                row["request__department__name"] or "No Department",
                row["total_steps"],
                row["breached_steps"],
                row["pending_breaches"],
                row["escalated_steps"],
            ])
        record_report_download(
            request,
            response,
            report_type="ANALYTICS",
            filename="approval_analytics.csv",
        )
        return response
