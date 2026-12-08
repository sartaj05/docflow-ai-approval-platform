from django.db.models import F
from django.db.models.signals import post_delete, post_save, pre_save
from django.dispatch import receiver

from apps.approvals.models import ApprovalWorkflow, ApprovalWorkflowStep


@receiver(pre_save, sender=ApprovalWorkflow)
def bump_workflow_version_on_change(sender, instance, **kwargs):
    if not instance.pk:
        return

    previous = sender.objects.filter(pk=instance.pk).values(
        "name",
        "category",
        "description",
        "is_active",
        "version",
    ).first()
    if not previous:
        return

    changed = any(
        previous[field] != getattr(instance, field)
        for field in ("name", "category", "description", "is_active")
    )
    if changed:
        instance.version = max(instance.version, previous.get("version") or 1) + 1


@receiver(post_save, sender=ApprovalWorkflowStep)
def bump_workflow_version_on_step_save(sender, instance, **kwargs):
    ApprovalWorkflow.objects.filter(pk=instance.workflow_id).update(version=F("version") + 1)


@receiver(post_delete, sender=ApprovalWorkflowStep)
def bump_workflow_version_on_step_delete(sender, instance, **kwargs):
    ApprovalWorkflow.objects.filter(pk=instance.workflow_id).update(version=F("version") + 1)
