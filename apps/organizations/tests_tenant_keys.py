from django.test import TestCase

from apps.accounts.models import User, UserRole
from apps.organizations.models import Organization, OrganizationEncryptionKey
from apps.organizations.services.tenant_keys import (
    decrypt_for_organization,
    encrypt_for_organization,
    rotate_key,
)


class TenantEncryptionKeyTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(name="Keys Org", email="keys@example.com")
        self.admin = User.objects.create_user(
            username="keys-admin",
            email="keys-admin@example.com",
            password="password-123",
        )
        self.admin.profile.organization = self.organization
        self.admin.profile.role = UserRole.ORG_ADMIN
        self.admin.profile.save(update_fields=["organization", "role", "updated_at"])

    def test_rotation_preserves_old_decryption_and_activates_new_key(self):
        first_ciphertext = encrypt_for_organization(self.organization, "legacy-value")
        first_key = OrganizationEncryptionKey.objects.get(organization=self.organization, version=1)
        second_key = rotate_key(self.organization, created_by=self.admin)
        second_ciphertext = encrypt_for_organization(self.organization, "new-value")

        self.assertEqual(decrypt_for_organization(self.organization, first_ciphertext), "legacy-value")
        self.assertEqual(decrypt_for_organization(self.organization, second_ciphertext), "new-value")
        self.assertFalse(OrganizationEncryptionKey.objects.get(pk=first_key.pk).is_active)
        self.assertTrue(second_key.is_active)

    def test_key_metadata_api_never_returns_key_material(self):
        self.client.force_login(self.admin)
        created = self.client.post("/api/v1/security/encryption-keys/", content_type="application/json")
        self.assertEqual(created.status_code, 201)
        self.assertNotIn("key_ciphertext", created.json())
        listed = self.client.get("/api/v1/security/encryption-keys/")
        self.assertEqual(listed.status_code, 200)
        self.assertEqual(len(listed.json()), 1)
