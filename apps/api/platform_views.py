from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.identity_views import is_org_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.organizations.models import OrganizationFeatureFlag
from apps.organizations.services.platform_settings import get_platform_settings


def _flag_data(flag):
    return {
        "id": flag.pk,
        "key": flag.key,
        "enabled": flag.enabled,
        "config": flag.config,
        "updated_at": flag.updated_at,
    }


def _settings_data(settings):
    return {
        "id": settings.pk,
        "maintenance_enabled": settings.maintenance_enabled,
        "maintenance_message": settings.maintenance_message,
        "api_rate_limit_per_minute": settings.api_rate_limit_per_minute,
        "updated_at": settings.updated_at,
    }


class OrganizationFeatureFlagView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        return Response([_flag_data(flag) for flag in OrganizationFeatureFlag.objects.filter(organization=organization)])

    def post(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage feature flags."}, status=403)
        key = str(request.data.get("key", "")).strip()
        config = request.data.get("config", {})
        if not key or not isinstance(config, dict):
            return Response({"detail": "key and an object config are required."}, status=400)
        flag, _ = OrganizationFeatureFlag.objects.update_or_create(
            organization=organization,
            key=key,
            defaults={
                "enabled": bool(request.data.get("enabled", False)),
                "config": config,
                "updated_by": request.user,
            },
        )
        return Response(_flag_data(flag), status=201)


class OrganizationPlatformSettingsView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        organization = get_user_organization(request.user)
        return Response(_settings_data(get_platform_settings(organization)))

    def patch(self, request):
        organization = get_user_organization(request.user)
        if not organization or not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can manage platform settings."}, status=403)
        settings = get_platform_settings(organization)
        if "api_rate_limit_per_minute" in request.data:
            try:
                rate = int(request.data["api_rate_limit_per_minute"])
            except (TypeError, ValueError):
                return Response({"detail": "api_rate_limit_per_minute must be an integer."}, status=400)
            if rate < 1 or rate > 10000:
                return Response({"detail": "api_rate_limit_per_minute must be between 1 and 10000."}, status=400)
            settings.api_rate_limit_per_minute = rate
        for field in ("maintenance_enabled", "maintenance_message"):
            if field in request.data:
                setattr(settings, field, request.data[field])
        settings.updated_by = request.user
        settings.save()
        return Response(_settings_data(settings))
