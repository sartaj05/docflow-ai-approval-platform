from celery import shared_task

from apps.reports.services.scheduled_reports import run_due_scheduled_reports


@shared_task
def run_scheduled_reports_task():
    return run_due_scheduled_reports()
