import secrets

from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.identity_views import is_org_admin
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.integrations.models import ChatNotificationChannel, ChatNotificationProvider
from apps.integrations.services.chat_notifications import send_chat_notification
from apps.integrations.services.webhook_service import validate_webhook_url


def _data(channel):
    return {"id": channel.pk, "name": channel.name, "provider": channel.provider, "events": channel.events, "is_active": channel.is_active, "last_delivery_at": channel.last_delivery_at, "webhook_configured": bool(channel.webhook_url)}


class ChatNotificationChannelView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def _organization(self, request):
        return get_user_organization(request.user) if is_org_admin(request.user) else False

    def get(self, request):
        organization = self._organization(request)
        if organization is False:
            return Response({"detail": "Only organization admins can manage chat notifications."}, status=403)
        return Response([_data(channel) for channel in ChatNotificationChannel.objects.filter(organization=organization)])

    def post(self, request):
        organization = self._organization(request)
        if organization is False:
            return Response({"detail": "Only organization admins can manage chat notifications."}, status=403)
        provider = str(request.data.get("provider", "")).upper()
        url = str(request.data.get("webhook_url", "")).strip()
        if provider not in ChatNotificationProvider.values or not request.data.get("name") or not url:
            return Response({"detail": "name, provider, and webhook_url are required."}, status=400)
        try:
            validate_webhook_url(url)
        except ValueError as error:
            return Response({"detail": str(error)}, status=400)
        channel = ChatNotificationChannel.objects.create(
            organization=organization, created_by=request.user,
            name=str(request.data["name"]).strip(), provider=provider,
            webhook_url=url, events=request.data.get("events", []),
        )
        return Response(_data(channel), status=201)


class ChatNotificationTestView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, pk):
        organization = get_user_organization(request.user)
        if not is_org_admin(request.user):
            return Response({"detail": "Only organization admins can test chat notifications."}, status=403)
        channel = ChatNotificationChannel.objects.filter(pk=pk, organization=organization, is_active=True).first()
        if not channel:
            return Response({"detail": "Chat channel not found."}, status=404)
        from apps.integrations.models import ChatNotificationDelivery
        delivery = ChatNotificationDelivery.objects.create(
            channel=channel, event_type="test", idempotency_key=f"test:{channel.pk}:{secrets.token_urlsafe(8)}",
            payload={"text": "DocFlow chat notification test", "status": "TEST"},
        )
        return Response(send_chat_notification(delivery), status=200)
