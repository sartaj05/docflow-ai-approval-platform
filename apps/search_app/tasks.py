from datetime import timedelta

from celery import shared_task
from django.utils import timezone

from apps.notifications.models import NotificationType
from apps.notifications.services.notification_service import create_notification
from apps.search_app.models import SearchAlert
from apps.search_app.services.semantic_search import semantic_search


@shared_task
def run_search_alerts_task():
    now = timezone.now()
    notified = 0
    checked = 0
    for alert in SearchAlert.objects.select_related("user", "organization").filter(is_active=True):
        interval = timedelta(hours=1 if alert.frequency == SearchAlert.Frequency.HOURLY else 24)
        if alert.last_run_at and alert.last_run_at > now - interval:
            continue
        matches = semantic_search(alert.user, alert.query, filters=alert.filters, limit=10)
        match_ids = [item["id"] for item in matches]
        new_matches = [item for item in matches if item["id"] not in (alert.last_match_ids or [])]
        if new_matches:
            create_notification(
                recipient=alert.user,
                organization=alert.organization,
                notification_type=NotificationType.INFO,
                title=f"Search alert: {alert.name}",
                message=f"{len(new_matches)} new document(s) match '{alert.query}'.",
                target_url="/search/?search_type=documents&q=" + alert.query,
                object_type="SearchAlert",
                object_id=alert.pk,
            )
            alert.last_notified_at = now
            notified += 1
        alert.last_match_ids = match_ids
        alert.last_run_at = now
        alert.save(update_fields=["last_match_ids", "last_run_at", "last_notified_at", "updated_at"])
        checked += 1
    return {"checked": checked, "notified": notified}
