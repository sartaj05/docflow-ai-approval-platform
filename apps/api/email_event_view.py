import hashlib
import hmac
import json

from django.conf import settings
from rest_framework.permissions import AllowAny
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.notifications.services.email_events import process_email_event


class EmailEventWebhookAPIView(APIView):
    authentication_classes = []
    permission_classes = [AllowAny]

    def post(self, request):
        secret = getattr(settings, "EMAIL_BOUNCE_WEBHOOK_SECRET", "")
        signature = request.headers.get("X-DocFlow-Webhook-Signature", "")
        expected = (
            hmac.new(secret.encode("utf-8"), request.body, hashlib.sha256).hexdigest()
            if secret
            else ""
        )
        if not secret or not signature or not hmac.compare_digest(signature, expected):
            return Response({"detail": "Invalid webhook signature."}, status=403)

        try:
            payload = json.loads(request.body.decode("utf-8"))
            result = process_email_event(
                event_type=payload.get("event_type"),
                email=payload.get("email"),
                reason=payload.get("reason", ""),
                provider_message_id=payload.get("provider_message_id", ""),
                metadata=payload.get("metadata", {}),
            )
        except (ValueError, TypeError, json.JSONDecodeError) as error:
            return Response({"detail": str(error)}, status=400)

        return Response(result, status=200)
