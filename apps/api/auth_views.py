from django.db import transaction
from django.utils import timezone
from rest_framework.authtoken.models import Token
from rest_framework.permissions import AllowAny, IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import AuthRefreshToken
from apps.api.permissions import HasActiveWorkspace
from apps.api.throttles import CredentialThrottle, RefreshTokenThrottle


def _workspace_error(request):
    if not request.user.is_authenticated:
        return Response({"detail": "Valid credentials are required."}, status=401)
    if not HasActiveWorkspace().has_permission(request, None):
        return Response({"detail": "An active organization workspace is required."}, status=403)
    return None


def _issue_tokens(user):
    Token.objects.filter(user=user).delete()
    access_token = Token.objects.create(user=user)
    refresh_record, refresh_token = AuthRefreshToken.issue(user)
    return {
        "token": access_token.key,
        "authorization_header": f"Token {access_token.key}",
        "refresh_token": refresh_token,
        "refresh_expires_at": refresh_record.expires_at,
    }


class APITokenView(APIView):
    permission_classes = [AllowAny]
    throttle_classes = [CredentialThrottle]

    def perform_authentication(self, request):
        # Run the credential/IP throttle before BasicAuthentication can reject
        # a bad password, so failed attempts consume the same budget.
        return None

    @transaction.atomic
    def post(self, request):
        error = _workspace_error(request)
        if error:
            return error
        return Response(_issue_tokens(request.user), status=201)

    def delete(self, request):
        error = _workspace_error(request)
        if error:
            return error
        deleted, _ = Token.objects.filter(user=request.user).delete()
        refresh_count = AuthRefreshToken.objects.filter(
            user=request.user,
            revoked_at__isnull=True,
        ).update(revoked_at=timezone.now())
        return Response({"revoked": bool(deleted or refresh_count)})


class RefreshTokenView(APIView):
    permission_classes = [AllowAny]
    throttle_classes = [RefreshTokenThrottle]

    @transaction.atomic
    def post(self, request):
        raw_refresh_token = str(request.data.get("refresh_token", "")).strip()
        record = AuthRefreshToken.consume(raw_refresh_token)
        if not record or not record.user.is_active or not record.user.profile.is_active:
            return Response({"detail": "Invalid or expired refresh token."}, status=401)
        record.revoked_at = timezone.now()
        record.save(update_fields=["revoked_at"])
        return Response(_issue_tokens(record.user))


class LogoutAllView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    @transaction.atomic
    def post(self, request):
        access_count, _ = Token.objects.filter(user=request.user).delete()
        refresh_count = AuthRefreshToken.objects.filter(
            user=request.user,
            revoked_at__isnull=True,
        ).update(revoked_at=timezone.now())
        return Response(
            {
                "access_tokens_revoked": access_count,
                "refresh_tokens_revoked": refresh_count,
            }
        )
