import hashlib
import secrets
from datetime import timedelta

from django.conf import settings
from django.contrib.auth.models import AbstractUser
from django.db import models
from django.utils import timezone

from apps.integrations.crypto import decrypt_secret, encrypt_secret


class UserRole(models.TextChoices):
    SUPER_ADMIN = "SUPER_ADMIN", "Super Admin"
    ORG_ADMIN = "ORG_ADMIN", "Organization Admin"
    DEPARTMENT_HEAD = "DEPARTMENT_HEAD", "Department Head"
    STAFF = "STAFF", "Staff/User"
    APPROVER = "APPROVER", "Approver"
    AUDITOR = "AUDITOR", "Auditor"


class User(AbstractUser):
    email = models.EmailField(unique=True)

    full_name = models.CharField(max_length=150, blank=True)

    is_email_verified = models.BooleanField(default=False)

    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    REQUIRED_FIELDS = ["email"]

    class Meta:
        indexes = [
            models.Index(fields=["email"]),
            models.Index(fields=["username"]),
            models.Index(fields=["is_active"]),
        ]

    def __str__(self):
        return self.full_name or self.username

    @property
    def display_name(self):
        return self.full_name or self.get_full_name() or self.username


class UserProfile(models.Model):
    user = models.OneToOneField(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="profile",
    )

    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="user_profiles",
        blank=True,
        null=True,
    )

    department = models.ForeignKey(
        "departments.Department",
        on_delete=models.SET_NULL,
        related_name="user_profiles",
        blank=True,
        null=True,
    )

    role = models.CharField(
        max_length=30,
        choices=UserRole.choices,
        default=UserRole.STAFF,
    )

    phone = models.CharField(max_length=20, blank=True)
    designation = models.CharField(max_length=120, blank=True)

    profile_photo = models.ImageField(
        upload_to="accounts/profile_photos/",
        blank=True,
        null=True,
    )

    # ==============================
    # Digital Signature Settings
    # ==============================

    signature_image = models.ImageField(
        upload_to="accounts/signatures/",
        blank=True,
        null=True,
        help_text="User signature image used for final approval certificates.",
    )

    signature_title = models.CharField(
        max_length=120,
        blank=True,
        help_text="Example: Final Approver, Department Head, Director.",
    )

    signature_enabled = models.BooleanField(
        default=True,
        help_text="Allow this user's signature to appear on approval certificates.",
    )

    is_active = models.BooleanField(default=True)

    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        indexes = [
            models.Index(fields=["organization", "role"]),
            models.Index(fields=["role"]),
            models.Index(fields=["is_active"]),
            models.Index(fields=["created_at"]),
        ]

    def __str__(self):
        return f"{self.user.display_name} - {self.get_role_display()}"

    @property
    def is_super_admin(self):
        return self.role == UserRole.SUPER_ADMIN

    @property
    def is_org_admin(self):
        return self.role == UserRole.ORG_ADMIN

    @property
    def is_department_head(self):
        return self.role == UserRole.DEPARTMENT_HEAD

    @property
    def is_staff_user(self):
        return self.role == UserRole.STAFF

    @property
    def is_approver(self):
        return self.role == UserRole.APPROVER

    @property
    def is_auditor(self):
        return self.role == UserRole.AUDITOR

    @property
    def certificate_signature_title(self):
        if self.signature_title:
            return self.signature_title

        if self.designation:
            return self.designation

        return self.get_role_display()


class EmailVerificationToken(models.Model):
    """Single-use, hashed token used to verify a user's email address."""

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="email_verification_tokens",
    )
    token_prefix = models.CharField(max_length=12)
    token_hash = models.CharField(max_length=64, unique=True)
    expires_at = models.DateTimeField()
    used_at = models.DateTimeField(blank=True, null=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["user", "used_at"]),
            models.Index(fields=["expires_at"]),
        ]

    @property
    def is_active(self):
        return self.used_at is None and self.expires_at > timezone.now()

    @classmethod
    def issue(cls, user, *, lifetime_hours=24):
        raw_token = secrets.token_urlsafe(32)
        token = cls.objects.create(
            user=user,
            token_prefix=raw_token[:12],
            token_hash=hashlib.sha256(raw_token.encode("utf-8")).hexdigest(),
            expires_at=timezone.now() + timedelta(hours=lifetime_hours),
        )
        return token, raw_token

    @classmethod
    def consume(cls, raw_token):
        if not raw_token:
            return None
        token_hash = hashlib.sha256(raw_token.encode("utf-8")).hexdigest()
        token = cls.objects.select_related("user").filter(
            token_hash=token_hash,
            used_at__isnull=True,
            expires_at__gt=timezone.now(),
        ).first()
        if not token:
            return None
        now = timezone.now()
        updated = cls.objects.filter(pk=token.pk, used_at__isnull=True).update(
            used_at=now
        )
        if not updated:
            return None
        token.used_at = now
        return token


class OrganizationInvitation(models.Model):
    """Single-use invitation for joining an organization workspace."""

    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="invitations",
    )
    email = models.EmailField()
    role = models.CharField(
        max_length=30,
        choices=UserRole.choices,
        default=UserRole.STAFF,
    )
    token_prefix = models.CharField(max_length=12)
    token_hash = models.CharField(max_length=64, unique=True)
    invited_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="sent_organization_invitations",
        null=True,
        blank=True,
    )
    accepted_user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="accepted_organization_invitations",
        null=True,
        blank=True,
    )
    expires_at = models.DateTimeField()
    accepted_at = models.DateTimeField(blank=True, null=True)
    revoked_at = models.DateTimeField(blank=True, null=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        constraints = [
            models.UniqueConstraint(
                fields=["organization", "email"],
                condition=models.Q(accepted_at__isnull=True, revoked_at__isnull=True),
                name="unique_active_org_invitation_email",
            ),
        ]
        indexes = [
            models.Index(fields=["organization", "email"]),
            models.Index(fields=["expires_at"]),
        ]

    @property
    def is_active(self):
        return (
            self.accepted_at is None
            and self.revoked_at is None
            and self.expires_at > timezone.now()
        )

    @classmethod
    def issue(cls, *, organization, email, role, invited_by=None, lifetime_days=7):
        raw_token = secrets.token_urlsafe(32)
        invitation = cls.objects.create(
            organization=organization,
            email=email.strip().lower(),
            role=role,
            token_prefix=raw_token[:12],
            token_hash=hashlib.sha256(raw_token.encode("utf-8")).hexdigest(),
            invited_by=invited_by,
            expires_at=timezone.now() + timedelta(days=lifetime_days),
        )
        return invitation, raw_token

    @classmethod
    def consume(cls, raw_token):
        if not raw_token:
            return None
        token_hash = hashlib.sha256(raw_token.encode("utf-8")).hexdigest()
        return cls.objects.select_related("organization").filter(
            token_hash=token_hash,
            accepted_at__isnull=True,
            revoked_at__isnull=True,
            expires_at__gt=timezone.now(),
        ).first()


class OrganizationMembership(models.Model):
    """Explicit tenant membership used for workspace switching and isolation."""

    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="organization_memberships",
    )
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="memberships",
    )
    role = models.CharField(
        max_length=30,
        choices=UserRole.choices,
        default=UserRole.STAFF,
    )
    is_active = models.BooleanField(default=True)
    is_default = models.BooleanField(default=False)
    joined_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-is_default", "organization__name"]
        constraints = [
            models.UniqueConstraint(
                fields=["user", "organization"],
                name="unique_user_organization_membership",
            ),
        ]
        indexes = [
            models.Index(fields=["user", "is_active"]),
            models.Index(fields=["organization", "is_active"]),
        ]

    def __str__(self):
        return f"{self.user.display_name} - {self.organization.name}"


class IdentityProvider(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="identity_providers",
    )
    name = models.CharField(max_length=120)
    issuer_url = models.URLField(max_length=500)
    client_id = models.CharField(max_length=255)
    client_secret = models.CharField(max_length=255)
    scopes = models.CharField(max_length=255, default="openid email profile")
    default_role = models.CharField(
        max_length=30,
        choices=UserRole.choices,
        default=UserRole.STAFF,
    )
    auto_provision_users = models.BooleanField(default=True)
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        unique_together = [("organization", "name")]

    def save(self, *args, **kwargs):
        self.client_secret = encrypt_secret(self.client_secret)
        super().save(*args, **kwargs)

    def get_client_secret(self):
        return decrypt_secret(self.client_secret)


class SCIMToken(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="scim_tokens",
    )
    name = models.CharField(max_length=120)
    token_prefix = models.CharField(max_length=12)
    token_hash = models.CharField(max_length=64, unique=True)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_scim_tokens",
        blank=True,
        null=True,
    )
    last_used_at = models.DateTimeField(blank=True, null=True)
    revoked_at = models.DateTimeField(blank=True, null=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]

    @property
    def is_active(self):
        return self.revoked_at is None

    @classmethod
    def issue(cls, *, organization, name, created_by=None):
        raw_token = secrets.token_urlsafe(32)
        token = cls.objects.create(
            organization=organization,
            name=name,
            token_prefix=raw_token[:8],
            token_hash=hashlib.sha256(raw_token.encode("utf-8")).hexdigest(),
            created_by=created_by,
        )
        return token, raw_token

    @classmethod
    def authenticate(cls, raw_token, organization_id):
        if not raw_token:
            return None
        token_hash = hashlib.sha256(raw_token.encode("utf-8")).hexdigest()
        token = cls.objects.filter(
            organization_id=organization_id,
            token_hash=token_hash,
            revoked_at__isnull=True,
        ).first()
        if token:
            cls.objects.filter(pk=token.pk).update(last_used_at=timezone.now())
        return token


class SCIMGroup(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="scim_groups",
    )
    external_id = models.CharField(max_length=255, blank=True, default="")
    display_name = models.CharField(max_length=255)
    members = models.ManyToManyField(
        settings.AUTH_USER_MODEL,
        related_name="scim_groups",
        blank=True,
    )
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["display_name"]
        constraints = [
            models.UniqueConstraint(
                fields=["organization", "display_name"],
                name="accounts_scimgroup_org_name_uniq",
            ),
        ]
        indexes = [
            models.Index(fields=["organization", "is_active"]),
            models.Index(fields=["organization", "external_id"]),
        ]

    def __str__(self):
        return f"{self.display_name} ({self.organization})"


class AuthRefreshToken(models.Model):
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.CASCADE,
        related_name="auth_refresh_tokens",
    )
    token_prefix = models.CharField(max_length=12)
    token_hash = models.CharField(max_length=64, unique=True)
    expires_at = models.DateTimeField()
    last_used_at = models.DateTimeField(blank=True, null=True)
    revoked_at = models.DateTimeField(blank=True, null=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["user", "revoked_at"]),
            models.Index(fields=["expires_at"]),
        ]

    @property
    def is_active(self):
        return self.revoked_at is None and self.expires_at > timezone.now()

    @classmethod
    def issue(cls, user, *, lifetime_days=30):
        raw_token = secrets.token_urlsafe(48)
        token = cls.objects.create(
            user=user,
            token_prefix=raw_token[:12],
            token_hash=hashlib.sha256(raw_token.encode("utf-8")).hexdigest(),
            expires_at=timezone.now() + timedelta(days=lifetime_days),
        )
        return token, raw_token

    @classmethod
    def consume(cls, raw_token):
        if not raw_token:
            return None
        token_hash = hashlib.sha256(raw_token.encode("utf-8")).hexdigest()
        token = cls.objects.select_related("user", "user__profile").filter(
            token_hash=token_hash,
            revoked_at__isnull=True,
            expires_at__gt=timezone.now(),
        ).first()
        if token:
            cls.objects.filter(pk=token.pk).update(last_used_at=timezone.now())
        return token


class ResourceAccessGrant(models.Model):
    class ResourceType(models.TextChoices):
        REQUEST = "REQUEST", "Approval request"
        DOCUMENT = "DOCUMENT", "Document"
        WORKFLOW = "WORKFLOW", "Workflow"
        REPORT = "REPORT", "Report"

    organization = models.ForeignKey(
        "organizations.Organization", on_delete=models.CASCADE,
        related_name="resource_access_grants",
    )
    user = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
        related_name="resource_access_grants",
    )
    resource_type = models.CharField(max_length=20, choices=ResourceType.choices)
    resource_id = models.PositiveBigIntegerField()
    permissions = models.JSONField(default=list)
    granted_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.SET_NULL,
        related_name="granted_resource_access", null=True, blank=True,
    )
    expires_at = models.DateTimeField(null=True, blank=True)
    is_active = models.BooleanField(default=True)
    revoked_at = models.DateTimeField(null=True, blank=True)
    revoked_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.SET_NULL,
        related_name="revoked_resource_access", null=True, blank=True,
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["organization", "resource_type", "resource_id"]),
            models.Index(fields=["user", "is_active", "expires_at"]),
        ]

    @property
    def is_current(self):
        return self.is_active and (
            self.expires_at is None or self.expires_at > timezone.now()
        )


class DelegatedAdminGrant(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization", on_delete=models.CASCADE,
        related_name="delegated_admin_grants",
    )
    delegate = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.CASCADE,
        related_name="delegated_admin_grants",
    )
    granted_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.SET_NULL,
        related_name="created_delegated_admin_grants", null=True, blank=True,
    )
    scopes = models.JSONField(default=list)
    expires_at = models.DateTimeField(null=True, blank=True)
    is_active = models.BooleanField(default=True)
    revoked_at = models.DateTimeField(null=True, blank=True)
    revoked_by = models.ForeignKey(
        settings.AUTH_USER_MODEL, on_delete=models.SET_NULL,
        related_name="revoked_delegated_admin_grants", null=True, blank=True,
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["organization", "delegate", "is_active"]),
            models.Index(fields=["expires_at"]),
        ]

    @property
    def is_current(self):
        return self.is_active and (
            self.expires_at is None or self.expires_at > timezone.now()
        )


class AccessPolicy(models.Model):
    class Effect(models.TextChoices):
        ALLOW = "ALLOW", "Allow"
        DENY = "DENY", "Deny"

    class ResourceType(models.TextChoices):
        REQUEST = "REQUEST", "Approval request"
        DOCUMENT = "DOCUMENT", "Document"
        WORKFLOW = "WORKFLOW", "Workflow"
        REPORT = "REPORT", "Report"

    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="access_policies",
    )
    name = models.CharField(max_length=150)
    resource_type = models.CharField(max_length=20, choices=ResourceType.choices)
    action = models.CharField(max_length=40, default="read")
    effect = models.CharField(max_length=10, choices=Effect.choices, default=Effect.ALLOW)
    role = models.CharField(max_length=30, blank=True)
    conditions = models.JSONField(default=dict, blank=True)
    starts_at = models.DateTimeField(blank=True, null=True)
    expires_at = models.DateTimeField(blank=True, null=True)
    is_active = models.BooleanField(default=True)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_access_policies",
        blank=True,
        null=True,
    )
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        constraints = [
            models.UniqueConstraint(
                fields=["organization", "name"],
                name="unique_access_policy_name",
            ),
        ]
        indexes = [
            models.Index(fields=["organization", "resource_type", "action", "is_active"]),
            models.Index(fields=["expires_at"]),
        ]

    def __str__(self):
        return f"{self.name} ({self.effect})"


class ServiceAccount(models.Model):
    organization = models.ForeignKey(
        "organizations.Organization",
        on_delete=models.CASCADE,
        related_name="service_accounts",
    )
    name = models.CharField(max_length=120)
    description = models.TextField(blank=True)
    created_by = models.ForeignKey(
        settings.AUTH_USER_MODEL,
        on_delete=models.SET_NULL,
        related_name="created_service_accounts",
        null=True,
        blank=True,
    )
    is_active = models.BooleanField(default=True)
    created_at = models.DateTimeField(auto_now_add=True)
    updated_at = models.DateTimeField(auto_now=True)

    class Meta:
        ordering = ["name"]
        constraints = [
            models.UniqueConstraint(
                fields=["organization", "name"],
                name="unique_service_account_name",
            ),
        ]

    def __str__(self):
        return f"{self.name} ({self.organization.name})"


class APIKey(models.Model):
    service_account = models.ForeignKey(
        ServiceAccount,
        on_delete=models.CASCADE,
        related_name="api_keys",
    )
    prefix = models.CharField(max_length=16)
    key_hash = models.CharField(max_length=64, unique=True)
    scopes = models.JSONField(default=list)
    expires_at = models.DateTimeField(null=True, blank=True)
    last_used_at = models.DateTimeField(null=True, blank=True)
    revoked_at = models.DateTimeField(null=True, blank=True)
    created_at = models.DateTimeField(auto_now_add=True)

    class Meta:
        ordering = ["-created_at"]
        indexes = [
            models.Index(fields=["service_account", "revoked_at"]),
            models.Index(fields=["prefix"]),
        ]

    @property
    def is_active(self):
        return self.revoked_at is None and (
            self.expires_at is None or self.expires_at > timezone.now()
        )

    def has_scope(self, scope):
        return "*" in self.scopes or scope in self.scopes

    @classmethod
    def issue(cls, *, service_account, scopes, expires_at=None):
        raw_key = f"dfk_{secrets.token_urlsafe(36)}"
        item = cls.objects.create(
            service_account=service_account,
            prefix=raw_key[:12],
            key_hash=hashlib.sha256(raw_key.encode("utf-8")).hexdigest(),
            scopes=sorted(set(scopes)),
            expires_at=expires_at,
        )
        return item, raw_key

    @classmethod
    def authenticate(cls, raw_key):
        if not raw_key:
            return None
        key_hash = hashlib.sha256(raw_key.encode("utf-8")).hexdigest()
        item = cls.objects.select_related(
            "service_account", "service_account__organization", "service_account__created_by",
        ).filter(
            key_hash=key_hash,
            revoked_at__isnull=True,
            service_account__is_active=True,
        ).first()
        if not item or not item.is_active:
            return None
        cls.objects.filter(pk=item.pk).update(last_used_at=timezone.now())
        return item
