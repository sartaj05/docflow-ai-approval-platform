from django.test import SimpleTestCase

from apps.api.bulk_views import BulkStepActionInputSerializer


class BulkApprovalConfirmationTests(SimpleTestCase):
    def test_decision_requires_explicit_confirmation(self):
        serializer = BulkStepActionInputSerializer(
            data={"step_ids": [1, 2], "action": "approve"}
        )

        self.assertFalse(serializer.is_valid())
        self.assertIn("confirm", serializer.errors)

    def test_confirmed_decision_is_valid(self):
        serializer = BulkStepActionInputSerializer(
            data={"step_ids": [1, 2], "action": "approve", "confirm": True}
        )

        self.assertTrue(serializer.is_valid(), serializer.errors)
