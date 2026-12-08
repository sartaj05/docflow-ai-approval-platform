from django.test import TestCase

from apps.accounts.models import User
from apps.organizations.models import Organization
from apps.search_app.models import SavedSearchFilter


class SavedSearchFilterTests(TestCase):
    def test_filter_is_scoped_to_user_and_organization(self):
        organization = Organization.objects.create(name="Search Org", email="search@example.com")
        user = User.objects.create_user(
            username="search-user",
            email="search-user@example.com",
            password="test-password",
        )
        item = SavedSearchFilter.objects.create(
            user=user,
            organization=organization,
            name="High-risk requests",
            filters={"search_type": "requests", "risk_level": "HIGH"},
        )

        self.assertEqual(item.filters["risk_level"], "HIGH")
        self.assertEqual(SavedSearchFilter.objects.filter(user=user).count(), 1)
