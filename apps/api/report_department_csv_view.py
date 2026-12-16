from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.report_views import ReportAccessMixin
from apps.reports.services.report_helpers import export_department_summary_to_csv
from apps.reports.services.history import record_report_download


class DepartmentReportCSVAPIView(ReportAccessMixin, APIView):
    def get(self, request):
        queryset = self.get_queryset(request)
        if queryset is None:
            return Response({"detail": "You do not have access to reports."}, status=403)
        response = export_department_summary_to_csv(queryset)
        record_report_download(
            request,
            response,
            report_type="DEPARTMENTS",
            filename="department_wise_report.csv",
        )
        return response
