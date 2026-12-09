from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.search_app.models import SearchAlert
from apps.search_app.services.semantic_search import semantic_search


def _alert_data(alert):
    return {
        "id": alert.pk,
        "name": alert.name,
        "query": alert.query,
        "filters": alert.filters,
        "frequency": alert.frequency,
        "is_active": alert.is_active,
        "last_run_at": alert.last_run_at,
        "last_notified_at": alert.last_notified_at,
        "created_at": alert.created_at,
    }


class SemanticSearchAPIView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        query = request.query_params.get("q", "")
        if not query.strip():
            return Response({"detail": "q is required."}, status=400)
        filters = {
            key: request.query_params.get(key)
            for key in ("status", "risk_level", "category", "priority", "department", "date_from", "date_to")
            if request.query_params.get(key) not in (None, "")
        }
        return Response({"query": query, "results": semantic_search(request.user, query, filters=filters)})


class SearchAlertView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        alerts = SearchAlert.objects.filter(user=request.user, organization=organization)
        return Response([_alert_data(alert) for alert in alerts])

    def post(self, request):
        organization = get_user_organization(request.user)
        name = str(request.data.get("name", "")).strip()
        query = str(request.data.get("query", "")).strip()
        filters = request.data.get("filters", {})
        frequency = str(request.data.get("frequency", SearchAlert.Frequency.DAILY)).upper()
        if not name or not query:
            return Response({"detail": "name and query are required."}, status=400)
        if not isinstance(filters, dict):
            return Response({"detail": "filters must be an object."}, status=400)
        if frequency not in SearchAlert.Frequency.values:
            return Response({"detail": "Unsupported alert frequency."}, status=400)
        alert = SearchAlert.objects.create(
            user=request.user,
            organization=organization,
            name=name,
            query=query,
            filters=filters,
            frequency=frequency,
        )
        return Response(_alert_data(alert), status=201)


class SearchAlertDetailView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get_object(self, request, pk):
        return SearchAlert.objects.filter(
            pk=pk,
            user=request.user,
            organization=get_user_organization(request.user),
        ).first()

    def patch(self, request, pk):
        alert = self.get_object(request, pk)
        if not alert:
            return Response({"detail": "Search alert not found."}, status=404)
        for field in ("name", "query", "filters", "frequency", "is_active"):
            if field in request.data:
                setattr(alert, field, request.data[field])
        if alert.frequency not in SearchAlert.Frequency.values:
            return Response({"detail": "Unsupported alert frequency."}, status=400)
        if not isinstance(alert.filters, dict):
            return Response({"detail": "filters must be an object."}, status=400)
        alert.save()
        return Response(_alert_data(alert))

    def delete(self, request, pk):
        alert = self.get_object(request, pk)
        if not alert:
            return Response({"detail": "Search alert not found."}, status=404)
        alert.delete()
        return Response(status=204)
