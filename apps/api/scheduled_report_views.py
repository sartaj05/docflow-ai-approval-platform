from rest_framework import serializers
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import UserRole
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.organizations.models import Organization
from apps.reports.models import ScheduledReport


class ScheduledReportSerializer(serializers.ModelSerializer):
    recipient_emails = serializers.ListField(
        child=serializers.EmailField(),
        min_length=1,
        max_length=20,
    )
    filters = serializers.JSONField(required=False)

    class Meta:
        model = ScheduledReport
        fields = [
            "id",
            "name",
            "report_type",
            "frequency",
            "recipient_emails",
            "filters",
            "next_run_at",
            "last_run_at",
            "last_status",
            "last_error",
            "is_active",
            "created_at",
            "updated_at",
        ]
        read_only_fields = [
            "id",
            "last_run_at",
            "last_status",
            "last_error",
            "created_at",
            "updated_at",
        ]

    def validate_filters(self, value):
        if not isinstance(value, dict):
            raise serializers.ValidationError("Report filters must be an object.")
        allowed = {"q", "status", "category", "priority", "risk_level", "department", "date_from", "date_to"}
        unknown = sorted(set(value) - allowed)
        if unknown:
            raise serializers.ValidationError(
                f"Unsupported report filters: {', '.join(unknown)}."
            )
        return value


class ScheduledReportAccessMixin:
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def _organization(self, request):
        if request.user.is_superuser:
            organization_id = request.data.get("organization_id") or request.query_params.get("organization_id")
            return Organization.objects.filter(pk=organization_id, is_active=True).first()
        return get_user_organization(request.user)

    def _can_manage(self, request):
        if request.user.is_superuser:
            return True
        profile = getattr(request.user, "profile", None)
        return bool(profile and profile.role == UserRole.ORG_ADMIN)


class ScheduledReportListView(ScheduledReportAccessMixin, APIView):
    def get(self, request):
        organization = self._organization(request)
        if not organization:
            return Response({"detail": "An active organization is required."}, status=400)
        queryset = ScheduledReport.objects.filter(organization=organization)
        return Response(ScheduledReportSerializer(queryset, many=True).data)

    def post(self, request):
        if not self._can_manage(request):
            return Response({"detail": "Only organization admins can manage scheduled reports."}, status=403)
        organization = self._organization(request)
        if not organization:
            return Response({"detail": "An active organization is required."}, status=400)
        serializer = ScheduledReportSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        item = serializer.save(organization=organization, created_by=request.user)
        return Response(ScheduledReportSerializer(item).data, status=201)


class ScheduledReportDetailView(ScheduledReportAccessMixin, APIView):
    def _get_object(self, request, pk):
        organization = self._organization(request)
        return ScheduledReport.objects.filter(pk=pk, organization=organization).first()

    def patch(self, request, pk):
        if not self._can_manage(request):
            return Response({"detail": "Only organization admins can manage scheduled reports."}, status=403)
        item = self._get_object(request, pk)
        if not item:
            return Response({"detail": "Scheduled report not found."}, status=404)
        serializer = ScheduledReportSerializer(item, data=request.data, partial=True)
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response(serializer.data)

    def delete(self, request, pk):
        if not self._can_manage(request):
            return Response({"detail": "Only organization admins can manage scheduled reports."}, status=403)
        item = self._get_object(request, pk)
        if not item:
            return Response({"detail": "Scheduled report not found."}, status=404)
        item.delete()
        return Response(status=204)
