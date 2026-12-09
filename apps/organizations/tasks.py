from celery import shared_task


@shared_task
def run_compliance_attestation_task():
    from apps.organizations.services.evidence_packs import run_due_attestations

    return run_due_attestations()
