import secrets
from urllib.parse import urlencode

import jwt
import requests
from django.conf import settings
from django.contrib.auth import login
from django.core import signing
from django.http import HttpResponseRedirect
from django.shortcuts import get_object_or_404, render
from django.urls import reverse

from apps.accounts.models import IdentityProvider, User


def _discovery(provider):
    response = requests.get(
        f"{provider.issuer_url.rstrip('/')}/.well-known/openid-configuration",
        timeout=getattr(settings, "SSO_HTTP_TIMEOUT", 10),
    )
    response.raise_for_status()
    return response.json()


def sso_start(request, provider_pk):
    if not getattr(settings, "SSO_ENABLED", False):
        return render(request, "accounts/sso_unavailable.html", status=503)
    provider = get_object_or_404(IdentityProvider, pk=provider_pk, is_active=True)
    discovery = _discovery(provider)
    nonce = secrets.token_urlsafe(16)
    state = signing.dumps({"provider_id": provider.pk, "nonce": nonce})
    redirect_uri = request.build_absolute_uri(reverse("accounts:sso_callback"))
    query = urlencode(
        {
            "response_type": "code",
            "client_id": provider.client_id,
            "redirect_uri": redirect_uri,
            "scope": provider.scopes,
            "state": state,
            "nonce": nonce,
        }
    )
    return HttpResponseRedirect(f"{discovery['authorization_endpoint']}?{query}")


def sso_callback(request):
    if not getattr(settings, "SSO_ENABLED", False):
        return render(request, "accounts/sso_unavailable.html", status=503)
    try:
        state = signing.loads(request.GET.get("state", ""), max_age=600)
        provider = IdentityProvider.objects.get(pk=state["provider_id"], is_active=True)
        code = request.GET["code"]
        discovery = _discovery(provider)
        redirect_uri = request.build_absolute_uri(reverse("accounts:sso_callback"))
        token_response = requests.post(
            discovery["token_endpoint"],
            data={
                "grant_type": "authorization_code",
                "code": code,
                "redirect_uri": redirect_uri,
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
        email = (claims.get("email") or "").strip().lower()
        if not email:
            raise ValueError("SSO identity did not provide an email address.")
        user = User.objects.filter(email=email).first()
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
        login(request, user, backend="django.contrib.auth.backends.ModelBackend")
        return HttpResponseRedirect("/dashboard/")
    except (KeyError, ValueError, signing.BadSignature, requests.RequestException, jwt.PyJWTError) as exc:
        return render(request, "accounts/sso_error.html", {"error": str(exc)}, status=400)
