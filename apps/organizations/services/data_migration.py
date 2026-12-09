import hashlib
import json

from django.db import transaction
from django.utils import timezone

from apps.accounts.models import User
from apps.approvals.models import ApprovalWorkflow, DocumentRequest, RequestStatus
from apps.documents.models import DocumentAttachment
from apps.organizations.models import (
    DataMigrationItem,
    DataMigrationJob,
    DataMigrationKind,
    DataMigrationStatus,
)


def _checksum(payload):
    encoded = json.dumps(payload, sort_keys=True, separators=(",", ":"), default=str).encode("utf-8")
    return hashlib.sha256(encoded).hexdigest()


def build_organization_export(organization):
    users = [
        {
            "external_id": f"user:{user.pk}",
            "username": user.username,
            "email": user.email,
            "full_name": user.full_name,
            "role": getattr(user.profile, "role", "STAFF"),
            "is_active": user.is_active,
        }
        for user in User.objects.select_related("profile").filter(profile__organization=organization)
    ]
    requests = [
        {
            "external_id": f"request:{item.pk}",
            "request_number": item.request_number,
            "title": item.title,
            "category": item.category,
            "priority": item.priority,
            "description": item.description,
            "status": item.status,
            "risk_level": item.risk_level,
            "created_by_email": item.created_by.email if item.created_by_id else "",
        }
        for item in DocumentRequest.objects.select_related("created_by").filter(organization=organization)
    ]
    attachments = [
        {
            "external_id": f"attachment:{item.pk}",
            "request_id": item.request_id,
            "original_filename": item.original_filename,
            "file_type": item.file_type,
            "file_size": item.file_size,
            "file_sha256": item.file_sha256,
            "virus_scan_status": item.virus_scan_status,
        }
        for item in DocumentAttachment.objects.filter(request__organization=organization)
    ]
    workflows = []
    for workflow in ApprovalWorkflow.objects.prefetch_related("steps").filter(organization=organization):
        workflows.append({
            "external_id": f"workflow:{workflow.pk}",
            "name": workflow.name,
            "is_active": workflow.is_active,
            "lifecycle_status": workflow.lifecycle_status,
            "steps": [
                {
                    "step_order": step.step_order,
                    "role_required": step.role_required,
                    "sla_hours": step.sla_hours,
                    "department_based": step.department_based,
                }
                for step in workflow.steps.all()
            ],
        })
    return {
        "export_version": 1,
        "organization": {"id": organization.pk, "name": organization.name, "slug": organization.slug},
        "users": users,
        "requests": requests,
        "attachments": attachments,
        "workflows": workflows,
        "exported_at": timezone.now().isoformat(),
    }


def _finish(job, artifact, counts):
    job.status = DataMigrationStatus.COMPLETED
    job.artifact = artifact
    job.record_counts = counts
    job.checksum = _checksum(artifact)
    job.error_message = ""
    job.completed_at = timezone.now()
    job.save(update_fields=["status", "artifact", "record_counts", "checksum", "error_message", "completed_at"])
    return job


def run_export(job):
    job.status = DataMigrationStatus.RUNNING
    job.started_at = timezone.now()
    job.save(update_fields=["status", "started_at"])
    try:
        artifact = build_organization_export(job.organization)
        counts = {key: len(value) for key, value in artifact.items() if isinstance(value, list)}
        return _finish(job, artifact, counts)
    except Exception as error:
        job.status = DataMigrationStatus.FAILED
        job.error_message = str(error)
        job.completed_at = timezone.now()
        job.save(update_fields=["status", "error_message", "completed_at"])
        raise


@transaction.atomic
def run_import(job):
    job.status = DataMigrationStatus.RUNNING
    job.started_at = timezone.now()
    job.save(update_fields=["status", "started_at"])
    payload = job.payload or {}
    imported = []
    requests_data = payload.get("requests", [])
    if not isinstance(requests_data, list) or len(requests_data) > 5000:
        raise ValueError("payload.requests must be a list containing at most 5000 records.")
    if job.dry_run:
        return _finish(job, {"dry_run": True, "planned_requests": len(requests_data)}, {"requests": len(requests_data)})
    creator = job.requested_by if job.requested_by and job.requested_by.profile.organization_id == job.organization_id else None
    for item in requests_data:
        external_id = str(item.get("external_id") or "").strip()
        if not external_id or not str(item.get("title", "")).strip():
            continue
        migration_item, created = DataMigrationItem.objects.get_or_create(
            job=job,
            external_id=external_id,
            defaults={"object_type": "DocumentRequest"},
        )
        if not created and migration_item.object_id:
            imported.append(migration_item.object_id)
            continue
        status = str(item.get("status", RequestStatus.DRAFT)).upper()
        if status not in RequestStatus.values:
            status = RequestStatus.DRAFT
        document_request = DocumentRequest.objects.create(
            organization=job.organization,
            created_by=creator,
            title=str(item["title"]).strip()[:255],
            category=str(item.get("category", "GENERAL")),
            priority=str(item.get("priority", "MEDIUM")),
            description=str(item.get("description", "")),
            status=status,
            risk_level=str(item.get("risk_level", "")),
        )
        migration_item.object_id = document_request.pk
        migration_item.save(update_fields=["object_id"])
        imported.append(document_request.pk)
    return _finish(job, {"imported_request_ids": imported}, {"requests": len(imported)})
