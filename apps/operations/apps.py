from django.apps import AppConfig


class OperationsConfig(AppConfig):
    default_auto_field = "django.db.models.BigAutoField"
    name = "apps.operations"
    label = "operations"

    def ready(self):
        from apps.operations.error_reporting import initialize_error_monitoring

        initialize_error_monitoring()
