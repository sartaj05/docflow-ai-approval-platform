from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace
from apps.reports.services.report_helpers import apply_report_filters, can_view_reports, get_report_queryset
from apps.reports.services.sla_forecast import build_sla_forecast


class SLAForecastView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        if not can_view_reports(request.user):
            return Response({"detail": "You do not have access to reports."}, status=403)
        try:
            horizon_days = min(90, max(1, int(request.query_params.get("horizon_days", 30))))
        except ValueError:
            return Response({"detail": "horizon_days must be an integer from 1 to 90."}, status=400)
        queryset = apply_report_filters(get_report_queryset(request.user), request)
        return Response(build_sla_forecast(queryset, horizon_days=horizon_days))
