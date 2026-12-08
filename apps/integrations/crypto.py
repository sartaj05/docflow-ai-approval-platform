import base64
import hashlib

from cryptography.fernet import Fernet, InvalidToken
from django.conf import settings


ENCRYPTED_SECRET_PREFIX = "enc:v1:"


class SecretDecryptionError(ValueError):
    """Raised when an encrypted integration secret cannot be opened."""


def _fernet_key():
    configured_key = getattr(settings, "INTEGRATION_ENCRYPTION_KEY", "")
    raw_key = (configured_key or settings.SECRET_KEY).encode("utf-8")
    try:
        decoded = base64.urlsafe_b64decode(raw_key)
    except (ValueError, TypeError):
        decoded = b""
    if len(decoded) != 32:
        return base64.urlsafe_b64encode(hashlib.sha256(raw_key).digest())
    return raw_key


def _fernet():
    return Fernet(_fernet_key())


def encrypt_secret(secret):
    if not secret:
        return secret
    if secret.startswith(ENCRYPTED_SECRET_PREFIX):
        return secret
    token = _fernet().encrypt(secret.encode("utf-8")).decode("ascii")
    return f"{ENCRYPTED_SECRET_PREFIX}{token}"


def decrypt_secret(secret):
    if not secret or not secret.startswith(ENCRYPTED_SECRET_PREFIX):
        # Existing installations may contain plaintext values. Keep those
        # readable so deployments can rotate them without breaking delivery.
        return secret
    token = secret[len(ENCRYPTED_SECRET_PREFIX) :].encode("ascii")
    try:
        return _fernet().decrypt(token).decode("utf-8")
    except (InvalidToken, UnicodeDecodeError, ValueError) as exc:
        raise SecretDecryptionError("Unable to decrypt integration secret.") from exc
