from django.urls import path

from apps.api.auth_views import APITokenView, LogoutAllView, RefreshTokenView
from apps.api.oidc_views import OIDCCallbackView, OIDCStartView


urlpatterns = [
    path("auth/token/", APITokenView.as_view(), name="token"),
    path("auth/token/refresh/", RefreshTokenView.as_view(), name="token-refresh"),
    path("auth/logout-all/", LogoutAllView.as_view(), name="logout-all"),
    path(
        "auth/sso/<int:provider_pk>/start/",
        OIDCStartView.as_view(),
        name="oidc-start",
    ),
    path("auth/sso/callback/", OIDCCallbackView.as_view(), name="oidc-callback"),
]
