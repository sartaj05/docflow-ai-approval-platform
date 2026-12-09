from django.urls import path

from apps.api.auth_views import APITokenView
from apps.api.oidc_views import OIDCCallbackView, OIDCStartView


urlpatterns = [
    path("auth/token/", APITokenView.as_view(), name="token"),
    path(
        "auth/sso/<int:provider_pk>/start/",
        OIDCStartView.as_view(),
        name="oidc-start",
    ),
    path("auth/sso/callback/", OIDCCallbackView.as_view(), name="oidc-callback"),
]
