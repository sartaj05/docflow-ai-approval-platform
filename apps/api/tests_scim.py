from django.test import TestCase

from apps.accounts.models import SCIMToken, User
from apps.organizations.models import Organization


class SCIMGroupTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="SCIM Org",
            email="scim@example.com",
        )
        owner = User.objects.create_user(
            username="scim-owner",
            email="scim-owner@example.com",
            password="Owner-password-42!",
        )
        self.token, self.raw_token = SCIMToken.issue(
            organization=self.organization,
            name="SCIM test token",
            created_by=owner,
        )
        self.user = User.objects.create_user(
            username="scim-member",
            email="member@example.com",
            password="Member-password-42!",
        )
        self.user.profile.organization = self.organization
        self.user.profile.save(update_fields=["organization", "updated_at"])
        self.auth = {"HTTP_AUTHORIZATION": f"Bearer {self.raw_token}"}

    def test_group_lifecycle_is_organization_scoped(self):
        created = self.client.post(
            f"/scim/v2/organizations/{self.organization.pk}/Groups",
            data={
                "displayName": "Approvers",
                "externalId": "approvers-1",
                "members": [{"value": str(self.user.pk)}],
            },
            content_type="application/json",
            **self.auth,
        )

        self.assertEqual(created.status_code, 201)
        self.assertEqual(created["Content-Type"].split(";")[0], "application/scim+json")
        group_id = created.json()["id"]
        self.assertEqual(created.json()["members"][0]["value"], str(self.user.pk))

        listed = self.client.get(
            f"/scim/v2/organizations/{self.organization.pk}/Groups",
            **self.auth,
        )
        self.assertEqual(listed.status_code, 200)
        self.assertEqual(listed.json()["totalResults"], 1)

        updated = self.client.patch(
            f"/scim/v2/organizations/{self.organization.pk}/Groups/{group_id}",
            data={
                "Operations": [
                    {
                        "op": "remove",
                        "path": "members",
                        "value": [{"value": str(self.user.pk)}],
                    }
                ]
            },
            content_type="application/scim+json",
            **self.auth,
        )
        self.assertEqual(updated.status_code, 200)
        self.assertEqual(updated.json()["members"], [])

        deleted = self.client.delete(
            f"/scim/v2/organizations/{self.organization.pk}/Groups/{group_id}",
            **self.auth,
        )
        self.assertEqual(deleted.status_code, 204)
