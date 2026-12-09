import tempfile

from django.core.files.uploadedfile import SimpleUploadedFile
from django.test import TestCase, override_settings

from apps.accounts.models import User, UserRole
from apps.approvals.models import DocumentRequest
from apps.documents.models import DocumentAttachment, VirusScanStatus
from apps.notifications.models import Notification
from apps.search_app.models import SearchAlert, SemanticDocumentIndex
from apps.search_app.services.semantic_search import index_attachment, semantic_search
from apps.search_app.tasks import run_search_alerts_task
from apps.organizations.models import Organization


@override_settings(MEDIA_ROOT=tempfile.gettempdir())
class SemanticSearchTests(TestCase):
    def setUp(self):
        self.organization = Organization.objects.create(
            name="Search Org",
            email="search@example.com",
        )
        self.user = User.objects.create_user(
            username="search-user",
            email="search-user@example.com",
            password="test-password",
        )
        self.user.profile.organization = self.organization
        self.user.profile.role = UserRole.STAFF
        self.user.profile.save(update_fields=["organization", "role", "updated_at"])
        self.request = DocumentRequest.objects.create(
            organization=self.organization,
            created_by=self.user,
            title="Vendor invoice approval",
            description="A purchase invoice for finance review.",
        )
        self.attachment = DocumentAttachment.objects.create(
            request=self.request,
            uploaded_by=self.user,
            file=SimpleUploadedFile("invoice.txt", b"invoice"),
            original_filename="invoice.txt",
            file_type="txt",
            file_size=7,
            extracted_text="Supplier invoice for finance payment review",
            virus_scan_status=VirusScanStatus.CLEAN,
        )

    def tearDown(self):
        if self.attachment.file:
            self.attachment.file.delete(save=False)

    def test_semantic_index_matches_document_terms(self):
        index_attachment(self.attachment)
        self.assertTrue(SemanticDocumentIndex.objects.filter(attachment=self.attachment).exists())
        results = semantic_search(self.user, "supplier payment")
        self.assertEqual(results[0]["id"], self.attachment.pk)
        self.assertEqual(results[0]["score"], 1.0)

    def test_search_alert_notifies_once_for_new_match(self):
        alert = SearchAlert.objects.create(
            user=self.user,
            organization=self.organization,
            name="Finance documents",
            query="supplier payment",
            frequency=SearchAlert.Frequency.HOURLY,
        )
        first = run_search_alerts_task.run()
        self.assertEqual(first["notified"], 1)
        self.assertEqual(Notification.objects.filter(recipient=self.user).count(), 1)
        alert.refresh_from_db()
        alert.last_run_at = None
        alert.save(update_fields=["last_run_at"])
        second = run_search_alerts_task.run()
        self.assertEqual(second["notified"], 0)
        self.assertEqual(Notification.objects.filter(recipient=self.user).count(), 1)

    def test_semantic_search_and_alert_api(self):
        self.client.force_login(self.user)
        response = self.client.get("/api/v1/search/semantic/?q=invoice%20finance")
        self.assertEqual(response.status_code, 200)
        self.assertEqual(response.json()["results"][0]["id"], self.attachment.pk)
        created = self.client.post(
            "/api/v1/search/alerts/",
            {"name": "Invoices", "query": "invoice finance", "frequency": "DAILY"},
            content_type="application/json",
        )
        self.assertEqual(created.status_code, 201)
        self.assertEqual(self.client.get("/api/v1/search/alerts/").status_code, 200)
