import secrets
from functools import partial

from django.db import transaction
from rest_framework import serializers
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.accounts.models import UserRole
from apps.api.permissions import HasActiveWorkspace, get_user_organization
from apps.integrations.models import (
    WebhookDelivery,
    WebhookEndpoint,
    WebhookEvent,
)
from apps.integrations.services.webhook_service import validate_webhook_url
from apps.integrations.services.webhook_service import _schedule_delivery
from apps.organizations.models import Organization


EVENT_VALUES = {value for value, _label in WebhookEvent.choices}


class WebhookEndpointInputSerializer(serializers.Serializer):
    name = serializers.CharField(max_length=150)
    url = serializers.URLField(max_length=500)
    secret = serializers.CharField(max_length=255, required=False, allow_blank=True)
    events = serializers.ListField(
        child=serializers.ChoiceField(choices=EVENT_VALUES),
        required=False,
        allow_empty=True,
    )
    is_active = serializers.BooleanField(required=False)

    def validate_url(self, value):
        try:
            validate_webhook_url(value)
        except ValueError as exc:
            raise serializers.ValidationError(str(exc))
        return value


def endpoint_data(endpoint, secret=None):
    data = {
        "id": endpoint.pk,
        "name": endpoint.name,
        "url": endpoint.url,
        "events": endpoint.events,
        "is_active": endpoint.is_active,
        "secret_configured": bool(endpoint.secret),
        "last_delivery_at": endpoint.last_delivery_at,
        "created_at": endpoint.created_at,
    }
    if secret is not None:
        data["secret"] = secret
    return data


def delivery_data(item):
    return {
        "id": item.pk,
        "event_id": str(item.event_id),
        "idempotency_key": item.idempotency_key,
        "replayed_from": item.replayed_from_id,
        "event_type": item.event_type,
        "endpoint": item.endpoint.name if item.endpoint_id else None,
        "status": item.status,
        "attempt_count": item.attempt_count,
        "response_status": item.response_status,
        "response_body": item.response_body,
        "error_message": item.error_message,
        "next_retry_at": item.next_retry_at,
        "created_at": item.created_at,
        "delivered_at": item.delivered_at,
        "updated_at": item.updated_at,
    }


class WebhookAccessMixin:
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def organization(self, request):
        if request.user.is_superuser:
            return None
        profile = getattr(request.user, "profile", None)
        if not profile or profile.role != UserRole.ORG_ADMIN:
            return False
        return get_user_organization(request.user)


class WebhookEndpointListView(WebhookAccessMixin, APIView):
    def get(self, request):
        organization = self.organization(request)
        if organization is False:
            return Response({"detail": "Only organization admins can manage webhooks."}, status=403)
        endpoints = WebhookEndpoint.objects.all()
        if organization is not None:
            endpoints = endpoints.filter(organization=organization)
        return Response([endpoint_data(item) for item in endpoints.order_by("name")])

    def post(self, request):
        organization = self.organization(request)
        if organization is False:
            return Response({"detail": "Only organization admins can manage webhooks."}, status=403)
        if organization is None:
            organization_id = request.data.get("organization_id")
            organization = Organization.objects.filter(
                pk=organization_id,
                is_active=True,
            ).first()
            if not organization:
                return Response({"detail": "organization_id is required for superusers."}, status=400)

        serializer = WebhookEndpointInputSerializer(data=request.data)
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        secret = values.get("secret") or secrets.token_urlsafe(32)
        endpoint = WebhookEndpoint.objects.create(
            organization=organization,
            created_by=request.user,
            name=values["name"],
            url=values["url"],
            secret=secret,
            events=values.get("events", []),
            is_active=values.get("is_active", True),
        )
        return Response(endpoint_data(endpoint, secret=secret), status=201)


class WebhookEndpointDetailView(WebhookAccessMixin, APIView):
    def get_endpoint(self, request, pk):
        organization = self.organization(request)
        if organization is False:
            return None, Response({"detail": "Only organization admins can manage webhooks."}, status=403)
        queryset = WebhookEndpoint.objects.all()
        if organization is not None:
            queryset = queryset.filter(organization=organization)
        endpoint = queryset.filter(pk=pk).first()
        if not endpoint:
            return None, Response({"detail": "Webhook endpoint not found."}, status=404)
        return endpoint, None

    def patch(self, request, pk):
        endpoint, error = self.get_endpoint(request, pk)
        if error:
            return error
        serializer = WebhookEndpointInputSerializer(
            data=request.data,
            partial=True,
        )
        serializer.is_valid(raise_exception=True)
        values = serializer.validated_data
        for field in ("name", "url", "events", "is_active"):
            if field in values:
                setattr(endpoint, field, values[field])
        secret = None
        if "secret" in values and values["secret"]:
            endpoint.secret = values["secret"]
            secret = endpoint.secret
        if request.data.get("rotate_secret"):
            endpoint.secret = secrets.token_urlsafe(32)
            secret = endpoint.secret
        endpoint.save()
        return Response(endpoint_data(endpoint, secret=secret))

    def delete(self, request, pk):
        endpoint, error = self.get_endpoint(request, pk)
        if error:
            return error
        endpoint.delete()
        return Response(status=204)


class WebhookDeliveryListView(WebhookAccessMixin, APIView):
    def get(self, request):
        organization = self.organization(request)
        if organization is False:
            return Response({"detail": "Only organization admins can view webhook deliveries."}, status=403)
        deliveries = WebhookDelivery.objects.select_related("endpoint")
        if organization is not None:
            deliveries = deliveries.filter(endpoint__organization=organization)
        return Response([delivery_data(item) for item in deliveries.order_by("-created_at")[:100]])


class WebhookDeliveryReplayView(WebhookAccessMixin, APIView):
    @transaction.atomic
    def post(self, request, pk):
        organization = self.organization(request)
        if organization is False:
            return Response({"detail": "Only organization admins can replay webhook deliveries."}, status=403)
        deliveries = WebhookDelivery.objects.select_related("endpoint")
        if organization is not None:
            deliveries = deliveries.filter(endpoint__organization=organization)
        delivery = deliveries.filter(pk=pk).first()
        if not delivery:
            return Response({"detail": "Webhook delivery not found."}, status=404)
        if not delivery.endpoint or not delivery.endpoint.is_active:
            return Response({"detail": "The webhook endpoint is inactive or deleted."}, status=409)
        replay = WebhookDelivery.objects.create(
            endpoint=delivery.endpoint,
            event_type=delivery.event_type,
            payload=delivery.payload,
            replayed_from=delivery,
            idempotency_key=f"replay:{delivery.event_id}:{secrets.token_urlsafe(12)}",
        )
        transaction.on_commit(partial(_schedule_delivery, replay.pk))
        return Response(delivery_data(replay), status=201)
