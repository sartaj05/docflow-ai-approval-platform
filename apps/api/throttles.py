import base64
import hashlib

from rest_framework.throttling import SimpleRateThrottle

from apps.api.permissions import get_request_organization, get_user_organization
from apps.organizations.models import OrganizationPlatformSettings


class CredentialThrottle(SimpleRateThrottle):
    """Rate-limit authentication attempts by source address and credential."""

    scope = "token-issue"

    def get_cache_key(self, request, view):
        credential = request.headers.get("Authorization", "")
        username = "anonymous"
        if credential.startswith("Basic "):
            try:
                decoded = base64.b64decode(credential[6:]).decode("utf-8")
                username = decoded.split(":", 1)[0].strip().lower() or username
            except (ValueError, UnicodeDecodeError):
                username = "malformed"
        elif getattr(request.user, "is_authenticated", False):
            username = request.user.get_username().lower()
        address = request.META.get("REMOTE_ADDR", "unknown")
        identity = hashlib.sha256(f"{address}:{username}".encode()).hexdigest()
        return self.cache_format % {"scope": self.scope, "ident": identity}


class RefreshTokenThrottle(CredentialThrottle):
    scope = "token-refresh"


class TenantRateThrottle(SimpleRateThrottle):
    """Rate-limit requests by active tenant and authenticated user/IP."""

    scope = "tenant"

    def _organization(self, request):
        organization = getattr(request, "_docflow_throttle_organization", None)
        if organization is None:
            organization = (
                get_request_organization(request)
                if hasattr(request, "session")
                else get_user_organization(request.user)
            )
            request._docflow_throttle_organization = organization
        return organization

    def get_rate(self):
        organization = getattr(self, "_organization_value", None)
        if not organization:
            return "120/minute"
        value = OrganizationPlatformSettings.objects.filter(
            organization=organization,
        ).values_list("api_rate_limit_per_minute", flat=True).first() or 120
        return f"{value}/minute"

    def allow_request(self, request, view):
        organization = self._organization(request)
        if not organization:
            return True
        self._organization_value = organization
        self.rate = self.get_rate()
        self.num_requests, self.duration = self.parse_rate(self.rate)
        return super().allow_request(request, view)

    def get_cache_key(self, request, view):
        organization = self._organization(request)
        if not organization:
            return None
        self._organization_value = organization
        self.scope = f"tenant-{organization.pk}"
        ident = request.user.pk if getattr(request.user, "is_authenticated", False) else request.META.get("REMOTE_ADDR", "unknown")
        return self.cache_format % {"scope": self.scope, "ident": ident}
