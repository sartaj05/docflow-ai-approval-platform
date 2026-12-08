from celery import shared_task

from apps.operations.alert_service import evaluate_alert_rules


@shared_task
def evaluate_operational_alerts_task():
    return evaluate_alert_rules()
