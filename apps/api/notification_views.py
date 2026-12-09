from django.utils import timezone
from django.utils.dateparse import parse_datetime
from rest_framework import serializers
from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.pagination import DefaultPagePagination
from apps.api.permissions import HasActiveWorkspace
from apps.notifications.models import Notification, NotificationPreference, PushDevice
from apps.notifications.services.preference_service import get_notification_preferences
from apps.notifications.services.notification_routing import is_quiet_hours, resolve_notification_channels


class NotificationSerializer(serializers.ModelSerializer):
    actor_name = serializers.SerializerMethodField()

    class Meta:
        model = Notification
        fields = [
            "id",
            "notification_type",
            "title",
            "message",
            "target_url",
            "object_type",
            "object_id",
            "is_read",
            "read_at",
            "actor_name",
            "created_at",
        ]

    def get_actor_name(self, obj):
        return obj.actor.display_name if obj.actor_id else None


class NotificationPreferenceSerializer(serializers.ModelSerializer):
    class Meta:
        model = NotificationPreference
        fields = [
            "in_app_enabled",
            "email_enabled",
            "watched_request_in_app",
            "watched_request_email",
            "comments_in_app",
            "comments_email",
            "approvals_in_app",
            "approvals_email",
            "documents_in_app",
            "documents_email",
            "ai_in_app",
            "ai_email",
            "reminders_in_app",
            "reminders_email",
            "certificates_in_app",
            "certificates_email",
            "daily_summary_email",
            "quiet_hours_enabled",
            "quiet_hours_start",
            "quiet_hours_end",
            "quiet_hours_timezone",
            "routing_rules",
        ]


class NotificationListView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        notifications = Notification.objects.select_related("actor").filter(
            recipient=request.user,
        )
        status_filter = request.query_params.get("status", "all").strip().lower()
        if status_filter == "unread":
            notifications = notifications.filter(is_read=False)
        elif status_filter == "read":
            notifications = notifications.filter(is_read=True)
        elif status_filter != "all":
            return Response(
                {"detail": "status must be all, read, or unread."},
                status=400,
            )

        notification_type = request.query_params.get("notification_type", "").strip()
        if notification_type:
            notifications = notifications.filter(notification_type=notification_type)

        unread_count = Notification.objects.filter(
            recipient=request.user,
            is_read=False,
        ).count()
        paginator = DefaultPagePagination()
        page = paginator.paginate_queryset(notifications, request, view=self)
        data = NotificationSerializer(page, many=True).data
        return Response({
            "count": notifications.count(),
            "unread_count": unread_count,
            "results": data,
        })


class NotificationUpdatesView(APIView):
    """Lightweight polling endpoint for live notification-center refreshes."""

    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        notifications = Notification.objects.select_related("actor").filter(
            recipient=request.user,
        )
        since = request.query_params.get("since", "").strip()
        if since:
            since_value = parse_datetime(since)
            if not since_value:
                return Response({"detail": "since must be an ISO datetime."}, status=400)
            notifications = notifications.filter(created_at__gt=since_value)

        latest = Notification.objects.filter(recipient=request.user).order_by("-created_at")
        unread_count = Notification.objects.filter(
            recipient=request.user,
            is_read=False,
        ).count()

        return Response(
            {
                "unread_count": unread_count,
                "latest_id": latest.values_list("id", flat=True).first(),
                "latest_created_at": latest.values_list("created_at", flat=True).first(),
                "has_new": notifications.exists(),
                "notifications": NotificationSerializer(
                    notifications.order_by("-created_at")[:20],
                    many=True,
                ).data,
            }
        )


class NotificationMarkReadView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request, notification_pk):
        notification = Notification.objects.filter(
            pk=notification_pk,
            recipient=request.user,
        ).first()
        if not notification:
            return Response({"detail": "Not found."}, status=404)
        notification.mark_as_read()
        return Response(NotificationSerializer(notification).data)


class NotificationMarkAllReadView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def post(self, request):
        updated = Notification.objects.filter(
            recipient=request.user,
            is_read=False,
        ).update(is_read=True, read_at=timezone.now())
        return Response({"marked_read": updated})


class NotificationPreferencesView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        preferences = get_notification_preferences(request.user)
        return Response(NotificationPreferenceSerializer(preferences).data)

    def patch(self, request):
        preferences = get_notification_preferences(request.user)
        serializer = NotificationPreferenceSerializer(
            preferences,
            data=request.data,
            partial=True,
        )
        serializer.is_valid(raise_exception=True)
        serializer.save()
        return Response(serializer.data)


class NotificationRoutingView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        category = request.query_params.get("category", "general")
        return Response({
            "category": category,
            "channels": resolve_notification_channels(request.user, category),
            "quiet_hours_active": is_quiet_hours(request.user),
        })


class PushDeviceView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        devices = PushDevice.objects.filter(user=request.user, is_active=True)
        return Response([
            {
                "id": device.pk,
                "platform": device.platform,
                "last_seen_at": device.last_seen_at,
                "created_at": device.created_at,
            }
            for device in devices
        ])

    def post(self, request):
        token = str(request.data.get("token", "")).strip()
        platform = str(request.data.get("platform", "")).strip().upper()
        if not token:
            return Response({"detail": "token is required."}, status=400)
        if platform not in PushDevice.Platform.values:
            return Response(
                {"detail": "platform must be ANDROID, IOS, or WEB."},
                status=400,
            )

        device, _ = PushDevice.objects.update_or_create(
            token=token,
            defaults={
                "user": request.user,
                "platform": platform,
                "is_active": True,
                "last_seen_at": timezone.now(),
            },
        )
        return Response(
            {
                "id": device.pk,
                "platform": device.platform,
                "is_active": device.is_active,
                "last_seen_at": device.last_seen_at,
            },
            status=201,
        )

    def delete(self, request):
        token = str(request.data.get("token", "")).strip()
        updated = PushDevice.objects.filter(user=request.user, token=token).update(
            is_active=False,
            last_seen_at=timezone.now(),
        )
        return Response({"deactivated": bool(updated)})
