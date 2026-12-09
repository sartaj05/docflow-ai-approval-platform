from django.urls import path

from apps.api.document_views import (
    AttachmentDownloadView,
    BulkAttachmentUploadView,
    RequestAttachmentListView,
)
from apps.api.duplicate_views import AttachmentDuplicateView


urlpatterns = [
    path(
        "requests/<int:request_pk>/attachments/",
        RequestAttachmentListView.as_view(),
        name="request-attachments",
    ),
    path(
        "requests/<int:request_pk>/attachments/bulk/",
        BulkAttachmentUploadView.as_view(),
        name="request-attachments-bulk",
    ),
    path(
        "attachments/<int:attachment_pk>/download/",
        AttachmentDownloadView.as_view(),
        name="attachment-download",
    ),
    path(
        "attachments/<int:attachment_pk>/duplicates/",
        AttachmentDuplicateView.as_view(),
        name="attachment-duplicates",
    ),
]
