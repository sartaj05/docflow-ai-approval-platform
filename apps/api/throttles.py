import base64
import hashlib

from rest_framework.throttling import SimpleRateThrottle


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
