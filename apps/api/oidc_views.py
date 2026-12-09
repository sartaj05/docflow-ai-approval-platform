import secrets
from urllib.parse import urlencode

import jwt
import requests
from django.conf import settings
from django.core import signing
from django.http import HttpResponseRedirect
from django.urls import reverse
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView
from rest_framework.authtoken.models import Token

from apps.accounts.models import IdentityProvider, User
from apps.accounts.sso_views import _discovery


STATE_SALT = "docflow-api-oidc"


def _allowed_redirect(uri):
    return uri in getattr(settings, "SSO_ALLOWED_REDIRECT_URIS", ())


def _redirect_uri(request):
    return request.query_params.get("redirect_uri") or getattr(
        settings,
        "SSO_DEFAULT_REDIRECT_URI",
        "docflow://auth/callback",
    )


def _provision_user(provider, claims):
    email = (claims.get("email") or "").strip().lower()
    if not email:
        raise ValueError("SSO identity did not provide an email address.")
    user = User.objects.filter(email=email).select_related("profile").first()
    if user and user.profile.organization_id != provider.organization_id:
        raise ValueError("This SSO identity belongs to another organization.")
    if not user:
        if not provider.auto_provision_users:
            raise ValueError("Automatic user provisioning is disabled for this provider.")
        username_base = email.split("@", 1)[0][:120]
        username = username_base
        suffix = 1
        while User.objects.filter(username=username).exists():
            suffix += 1
            username = f"{username_base[:110]}-{suffix}"
        user = User.objects.create_user(
            username=username,
            email=email,
            full_name=claims.get("name", ""),
        )
        profile = user.profile
        profile.organization_id = provider.organization_id
        profile.role = provider.default_role
        profile.is_active = True
        profile.save(update_fields=["organization", "role", "is_active", "updated_at"])
    if not user.is_active or not user.profile.is_active:
        raise ValueError("This user is inactive.")
    return user


def _exchange_code(request, provider, state, code):
    discovery = _discovery(provider)
    callback_uri = request.build_absolute_uri(reverse("api:oidc-callback"))
    token_response = requests.post(
        discovery["token_endpoint"],
        data={
            "grant_type": "authorization_code",
            "code": code,
            "redirect_uri": callback_uri,
            "client_id": provider.client_id,
            "client_secret": provider.get_client_secret(),
        },
        timeout=getattr(settings, "SSO_HTTP_TIMEOUT", 10),
    )
    token_response.raise_for_status()
    tokens = token_response.json()
    id_token = tokens.get("id_token")
    if not id_token:
        raise ValueError("Identity provider did not return an ID token.")
    signing_key = jwt.PyJWKClient(discovery["jwks_uri"]).get_signing_key_from_jwt(id_token).key
    claims = jwt.decode(
        id_token,
        signing_key,
        algorithms=["RS256", "ES256"],
        audience=provider.client_id,
        issuer=provider.issuer_url.rstrip("/"),
    )
    if claims.get("nonce") != state["nonce"]:
        raise ValueError("SSO nonce validation failed.")
    return _provision_user(provider, claims)


class OIDCStartView(APIView):
    permission_classes = [AllowAny]

    def get(self, request, provider_pk):
        if not getattr(settings, "SSO_ENABLED", False):
            return Response({"detail": "SSO is disabled."}, status=503)
        redirect_uri = _redirect_uri(request)
        if not _allowed_redirect(redirect_uri):
            return Response({"detail": "redirect_uri is not registered."}, status=400)
        provider = IdentityProvider.objects.filter(pk=provider_pk, is_active=True).first()
        if not provider:
            return Response({"detail": "Identity provider not found."}, status=404)
        try:
            discovery = _discovery(provider)
        except requests.RequestException as error:
            return Response({"detail": f"OIDC discovery failed: {error}"}, status=502)
        nonce = secrets.token_urlsafe(24)
        state = signing.dumps(
            {
                "provider_id": provider.pk,
                "nonce": nonce,
                "redirect_uri": redirect_uri,
            },
            salt=STATE_SALT,
        )
        callback_uri = request.build_absolute_uri(reverse("api:oidc-callback"))
        query = urlencode(
            {
                "response_type": "code",
                "client_id": provider.client_id,
                "redirect_uri": callback_uri,
                "scope": provider.scopes,
                "state": state,
                "nonce": nonce,
            }
        )
        return Response(
            {
                "authorization_url": f"{discovery['authorization_endpoint']}?{query}",
                "state": state,
                "redirect_uri": redirect_uri,
            }
        )


class OIDCCallbackView(APIView):
    permission_classes = [AllowAny]

    def get(self, request):
        state_value = request.query_params.get("state", "")
        try:
            state = signing.loads(state_value, max_age=600, salt=STATE_SALT)
            redirect_uri = state["redirect_uri"]
            if not _allowed_redirect(redirect_uri):
                raise ValueError("redirect_uri is not registered.")
            provider = IdentityProvider.objects.get(pk=state["provider_id"], is_active=True)
            if request.query_params.get("error"):
                raise ValueError(request.query_params["error"])
            code = request.query_params["code"]
            user = _exchange_code(request, provider, state, code)
            Token.objects.filter(user=user).delete()
            token = Token.objects.create(user=user)
            return HttpResponseRedirect(
                f"{redirect_uri}?{urlencode({'token': token.key})}"
            )
        except (
            KeyError,
            ValueError,
            IdentityProvider.DoesNotExist,
            signing.BadSignature,
            requests.RequestException,
            jwt.PyJWTError,
        ) as error:
            if "redirect_uri" in locals() and _allowed_redirect(redirect_uri):
                return HttpResponseRedirect(
                    f"{redirect_uri}?{urlencode({'error': str(error)})}"
                )
            return Response({"detail": str(error)}, status=400)
