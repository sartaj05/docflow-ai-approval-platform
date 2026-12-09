import base64
import secrets

from cryptography.fernet import Fernet
from django.db import transaction
from django.utils import timezone

from apps.integrations.crypto import decrypt_secret, encrypt_secret
from apps.organizations.models import OrganizationEncryptionKey


TENANT_CIPHERTEXT_PREFIX = "tenant:v1:"


def _create_key_material():
    return Fernet.generate_key()


def create_initial_key(organization, created_by=None):
    existing = OrganizationEncryptionKey.objects.filter(organization=organization, is_active=True).first()
    if existing:
        return existing
    return rotate_key(organization, created_by=created_by)


@transaction.atomic
def rotate_key(organization, created_by=None):
    current = OrganizationEncryptionKey.objects.select_for_update().filter(
        organization=organization,
        is_active=True,
    ).first()
    if current:
        current.is_active = False
        current.retired_at = timezone.now()
        current.save(update_fields=["is_active", "retired_at"])
    version = (OrganizationEncryptionKey.objects.filter(organization=organization).order_by("-version").values_list("version", flat=True).first() or 0) + 1
    raw_key = _create_key_material()
    return OrganizationEncryptionKey.objects.create(
        organization=organization,
        version=version,
        key_ciphertext=encrypt_secret(raw_key.decode("ascii")),
        created_by=created_by,
        is_active=True,
    )


def get_active_key(organization):
    return create_initial_key(organization)


def _fernet_for(key_record):
    raw_key = decrypt_secret(key_record.key_ciphertext).encode("ascii")
    return Fernet(raw_key)


def encrypt_for_organization(organization, value):
    if value is None:
        return None
    key_record = get_active_key(organization)
    token = _fernet_for(key_record).encrypt(str(value).encode("utf-8")).decode("ascii")
    return f"{TENANT_CIPHERTEXT_PREFIX}{key_record.version}:{token}"


def decrypt_for_organization(organization, ciphertext):
    if ciphertext is None:
        return None
    value = str(ciphertext)
    if not value.startswith(TENANT_CIPHERTEXT_PREFIX):
        raise ValueError("Unsupported tenant ciphertext format.")
    try:
        version_text, token = value[len(TENANT_CIPHERTEXT_PREFIX):].split(":", 1)
        version = int(version_text)
    except (TypeError, ValueError) as error:
        raise ValueError("Invalid tenant ciphertext format.") from error
    key_record = OrganizationEncryptionKey.objects.filter(
        organization=organization,
        version=version,
    ).first()
    if not key_record:
        raise ValueError("Tenant encryption key version was not found.")
    return _fernet_for(key_record).decrypt(token.encode("ascii")).decode("utf-8")
