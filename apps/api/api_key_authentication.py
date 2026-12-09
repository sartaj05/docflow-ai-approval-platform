from rest_framework.authentication import BaseAuthentication, get_authorization_header
from rest_framework.exceptions import AuthenticationFailed

from apps.accounts.models import APIKey


class ScopedAPIKeyAuthentication(BaseAuthentication):
    keyword = b"apikey"

    def authenticate(self, request):
        raw_key = request.META.get("HTTP_X_API_KEY", "").strip()
        auth = get_authorization_header(request).split()
        if not raw_key and len(auth) == 2 and auth[0].lower() == self.keyword:
            raw_key = auth[1].decode("utf-8")
        if not raw_key:
            return None
        api_key = APIKey.authenticate(raw_key)
        if not api_key or not api_key.service_account.created_by:
            raise AuthenticationFailed("Invalid or inactive API key.")
        user = api_key.service_account.created_by
        if not user.is_active:
            raise AuthenticationFailed("The service account owner is inactive.")
        return user, api_key
