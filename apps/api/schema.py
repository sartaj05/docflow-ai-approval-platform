from rest_framework.permissions import IsAuthenticated
from rest_framework.response import Response
from rest_framework.views import APIView

from apps.api.permissions import HasActiveWorkspace


def operation(summary, description, status="200", parameters=None, request_body=None):
    result = {
        "summary": summary,
        "responses": {status: {"description": description}},
    }
    if parameters:
        result["parameters"] = parameters
    if request_body:
        result["requestBody"] = request_body
    return result


def path_parameter(name):
    return {
        "name": name,
        "in": "path",
        "required": True,
        "schema": {"type": "integer"},
    }


class OpenAPISchemaView(APIView):
    permission_classes = [IsAuthenticated, HasActiveWorkspace]

    def get(self, request):
        request_filters = [
            {"name": "status", "in": "query", "schema": {"type": "string"}},
            {"name": "category", "in": "query", "schema": {"type": "string"}},
            {"name": "priority", "in": "query", "schema": {"type": "string"}},
            {"name": "q", "in": "query", "schema": {"type": "string"}},
            {"name": "date_from", "in": "query", "schema": {"type": "string", "format": "date"}},
            {"name": "date_to", "in": "query", "schema": {"type": "string", "format": "date"}},
            {"name": "department", "in": "query", "schema": {"type": "integer"}},
            {"name": "page", "in": "query", "schema": {"type": "integer"}},
            {"name": "page_size", "in": "query", "schema": {"type": "integer", "maximum": 100}},
        ]
        request_body = {
            "required": True,
            "content": {
                "application/json": {
                    "schema": {
                        "type": "object",
                        "required": ["title"],
                        "properties": {
                            "title": {"type": "string"},
                            "category": {"type": "string"},
                            "priority": {"type": "string"},
                            "description": {"type": "string"},
                            "department": {"type": "integer", "nullable": True},
                            "workflow": {"type": "integer", "nullable": True},
                        },
                    },
                },
            },
        }
        upload_body = {
            "required": True,
            "content": {
                "multipart/form-data": {
                    "schema": {
                        "type": "object",
                        "required": ["file"],
                        "properties": {
                            "file": {"type": "string", "format": "binary"},
                        },
                    },
                },
            },
        }
        paths = {
            "/": {
                "get": operation("List API resources", "Resource links."),
            },
            "/requests/": {
                "get": operation(
                    "List requests visible to the current user",
                    "Paginated request results.",
                    parameters=request_filters,
                ),
                "post": operation(
                    "Create a request draft",
                    "Draft created or validation errors returned.",
                    status="201",
                    request_body=request_body,
                ),
            },
            "/requests/{id}/": {
                "parameters": [path_parameter("id")],
                "get": operation("Get request details", "Request details."),
                "patch": operation("Edit the creator's draft", "Updated request."),
            },
            "/requests/{id}/submit/": {
                "parameters": [path_parameter("id")],
                "post": operation("Submit a draft into its approval workflow", "Submitted request."),
            },
            "/requests/{id}/cancel/": {
                "parameters": [path_parameter("id")],
                "post": operation("Cancel an eligible request", "Cancelled request."),
            },
            "/requests/{id}/archive/": {
                "parameters": [path_parameter("id")],
                "get": operation(
                    "Download the final archive for an approved request",
                    "ZIP archive with request history and documents.",
                ),
            },
            "/workflows/": {
                "get": operation("List active organization workflows", "Workflow options."),
            },
            "/departments/": {
                "get": operation("List active organization departments", "Department options."),
            },
            "/inbox/": {
                "get": operation("List pending steps assigned to the current user", "Approval inbox."),
            },
            "/inbox/bulk-action/": {
                "post": operation(
                    "Bulk approve, reject, or comment on assigned steps",
                    "Counts and per-step errors.",
                ),
            },
            "/approval-steps/{step_pk}/approve/": {
                "parameters": [path_parameter("step_pk")],
                "post": operation("Approve an assigned step", "Approval result."),
            },
            "/approval-steps/{step_pk}/reject/": {
                "parameters": [path_parameter("step_pk")],
                "post": operation("Reject an assigned step", "Rejection result."),
            },
            "/approval-steps/{step_pk}/comment/": {
                "parameters": [path_parameter("step_pk")],
                "post": operation("Comment on an assigned step", "Comment result."),
            },
            "/requests/{id}/timeline/": {
                "parameters": [path_parameter("id")],
                "get": operation("Get request activity history", "Timeline items."),
            },
            "/requests/{id}/watch/": {
                "parameters": [path_parameter("id")],
                "post": operation("Set whether the current user watches a request", "Watcher state."),
            },
            "/requests/{request_pk}/attachments/": {
                "parameters": [path_parameter("request_pk")],
                "get": operation("List request attachments", "Attachment metadata."),
                "post": operation(
                    "Upload a file to the creator's draft",
                    "Uploaded attachment.",
                    status="201",
                    request_body=upload_body,
                ),
            },
            "/attachments/{attachment_pk}/download/": {
                "parameters": [path_parameter("attachment_pk")],
                "get": operation("Download an authorized attachment", "File content."),
            },
            "/notifications/": {
                "get": operation("List current user's notifications", "Notification results."),
            },
            "/notifications/updates/": {
                "get": operation("Poll live notification updates", "Unread count and recent notifications."),
            },
            "/notifications/{notification_pk}/read/": {
                "parameters": [path_parameter("notification_pk")],
                "post": operation("Mark a notification as read", "Updated notification."),
            },
            "/notifications/read-all/": {
                "post": operation("Mark all current user's notifications as read", "Number marked read."),
            },
            "/notifications/preferences/": {
                "get": operation("Get notification preferences", "Current preferences."),
                "patch": operation("Update notification preferences", "Saved preferences."),
            },
            "/reports/summary/": {
                "get": operation(
                    "Get request, department, and risk summaries",
                    "Aggregated report data for the user's permitted scope.",
                ),
            },
            "/reports/requests.csv": {
                "get": operation(
                    "Export filtered requests as CSV",
                    "CSV file containing requests in the user's permitted scope.",
                ),
            },
            "/reports/analytics.csv": {
                "get": operation(
                    "Export advanced analytics as CSV",
                    "CSV containing turnaround and SLA metrics.",
                ),
            },
            "/webhooks/": {
                "get": operation("List webhook endpoints", "Organization-scoped webhook endpoints."),
                "post": operation("Create a webhook endpoint", "Created endpoint and its signing secret."),
            },
            "/webhooks/{id}/": {
                "patch": operation("Update a webhook endpoint", "Updated endpoint."),
                "delete": operation("Delete a webhook endpoint", "Webhook endpoint removed."),
            },
            "/webhooks/deliveries/": {
                "get": operation("List webhook deliveries", "Recent webhook delivery attempts."),
            },
            "/profile/": {
                "get": operation("Read the current profile", "Authenticated profile and organization context."),
            },
            "/profile/contact/": {
                "patch": operation("Update profile contact details", "Updated profile."),
            },
            "/search/": {
                "get": operation(
                    "Search authorized workspace records",
                    "Requests, users, departments, documents, and audit logs.",
                ),
            },
            "/search/suggestions/": {
                "get": operation("Suggest matching requests", "Request title and number suggestions."),
            },
            "/search/saved-filters/": {
                "get": operation("List saved search filters", "User and organization-scoped saved filters."),
                "post": operation("Create a saved search filter", "Created saved filter.", status="201"),
            },
            "/search/saved-filters/{id}/": {
                "parameters": [path_parameter("id")],
                "patch": operation("Update a saved search filter", "Updated saved filter."),
                "delete": operation("Delete a saved search filter", "Saved filter removed.", status="204"),
            },
            "/audit-logs/": {
                "get": operation("Browse organization audit logs", "Paginated audit events for authorized roles."),
            },
            "/audit-logs/export/": {
                "get": operation("Export organization audit logs", "CSV audit export."),
            },
            "/audit-logs/verify/": {
                "get": operation("Verify the audit hash chain", "Chain verification result."),
            },
            "/requests/{id}/audit/": {
                "parameters": [path_parameter("id")],
                "get": operation("Read request audit history", "Audit events for an authorized request."),
            },
            "/requests/{id}/discussion/": {
                "parameters": [path_parameter("id")],
                "get": operation("List request discussion comments", "Discussion threads for an authorized request."),
            },
            "/requests/{id}/discussion/comments/": {
                "parameters": [path_parameter("id")],
                "post": operation("Add a request discussion comment", "Created comment.", status="201"),
            },
            "/requests/{id}/watchers/": {
                "parameters": [path_parameter("id")],
                "get": operation("List request watchers", "Active watchers on an authorized request."),
            },
            "/requests/{id}/watch/preferences/": {
                "parameters": [path_parameter("id")],
                "get": operation("Read watcher preferences", "Current watcher notification settings."),
                "patch": operation("Update watcher preferences", "Updated watcher notification settings."),
            },
            "/requests/{id}/certificate/": {
                "parameters": [path_parameter("id")],
                "get": operation("Read approval certificate metadata", "Certificate metadata for an approved request."),
            },
            "/requests/{id}/certificate.pdf/": {
                "parameters": [path_parameter("id")],
                "get": operation("Download an approval certificate", "Certificate PDF."),
            },
            "/requests/{id}/signature/": {
                "parameters": [path_parameter("id")],
                "get": operation("Read electronic signature status", "Signature request status."),
                "post": operation("Request an electronic signature", "Created signature request.", status="201"),
            },
            "/requests/{id}/signature/{action}/": {
                "parameters": [path_parameter("id"), {"name": "action", "in": "path", "required": True, "schema": {"type": "string", "enum": ["sign", "decline"]}}],
                "post": operation("Sign or decline an electronic signature request", "Updated signature status."),
            },
            "/requests/{id}/approval-actions/": {
                "parameters": [path_parameter("id")],
                "get": operation("Read approval action history", "Paginated approval actions."),
            },
            "/templates/": {
                "get": operation("List request templates", "Organization request templates."),
                "post": operation("Create a request template", "Created request template.", status="201"),
            },
            "/templates/{id}/": {
                "parameters": [path_parameter("id")],
                "get": operation("Read a request template", "Request template details."),
                "patch": operation("Update a request template", "Updated request template."),
                "delete": operation("Delete a request template", "Request template removed.", status="204"),
            },
            "/templates/{id}/use/": {
                "parameters": [path_parameter("id")],
                "post": operation("Create a draft from a request template", "Created request draft.", status="201"),
            },
            "/delegations/": {
                "get": operation("List approval delegations", "Visible organization delegations."),
            },
            "/delegations/create/": {
                "post": operation("Create an approval delegation", "Created delegation.", status="201"),
            },
            "/delegations/{id}/deactivate/": {
                "parameters": [path_parameter("id")],
                "post": operation("Deactivate an approval delegation", "Deactivated delegation."),
            },
            "/delegation-candidates/": {
                "get": operation("List delegation candidates", "Eligible organization users."),
            },
            "/policies/": {
                "get": operation("List approval policies", "Organization policy rules."),
            },
            "/policy-evaluations/": {
                "get": operation("List policy evaluations", "Paginated policy evaluation history."),
            },
            "/policies/simulate/": {
                "post": operation("Simulate approval policy rules", "Policy simulation result."),
            },
            "/ai-review/queue/": {
                "get": operation("List AI review queue", "Attachments requiring human AI review."),
            },
            "/ai-review/{attachment_pk}/decision/": {
                "parameters": [path_parameter("attachment_pk")],
                "post": operation("Record an AI review decision", "Updated AI review result."),
            },
            "/identity/providers/": {
                "get": operation("List identity providers", "Active organization SSO providers."),
                "post": operation("Create an identity provider", "Created identity provider.", status="201"),
            },
            "/identity/scim-tokens/": {
                "get": operation("List SCIM tokens", "Organization SCIM token metadata."),
                "post": operation("Issue a SCIM token", "New SCIM token secret.", status="201"),
                "delete": operation("Revoke a SCIM token", "SCIM token revoked.", status="204"),
            },
            "/attachments/{attachment_pk}/versions/": {
                "parameters": [path_parameter("attachment_pk")],
                "get": operation("List document versions", "Authorized historical document versions."),
            },
            "/attachments/{attachment_pk}/versions/{version_pk}/compare/": {
                "parameters": [path_parameter("attachment_pk"), path_parameter("version_pk")],
                "get": operation("Compare a document version", "Extracted text difference."),
            },
            "/attachments/{attachment_pk}/versions/{version_pk}/download/": {
                "parameters": [path_parameter("attachment_pk"), path_parameter("version_pk")],
                "get": operation("Download a historical document version", "Historical file content."),
            },
            "/attachments/{attachment_pk}/versions/{version_pk}/restore/": {
                "parameters": [path_parameter("attachment_pk"), path_parameter("version_pk")],
                "post": operation("Restore a document version", "Restored document version."),
            },
            "/attachments/{attachment_pk}/manual-correction/": {
                "parameters": [path_parameter("attachment_pk")],
                "patch": operation("Save corrected document text", "Updated extracted text."),
            },
            "/attachments/{attachment_pk}/reprocess-ai/": {
                "parameters": [path_parameter("attachment_pk")],
                "post": operation("Reprocess document AI analysis", "Queued AI reprocessing."),
            },
            "/attachments/{attachment_pk}/ai-history/": {
                "parameters": [path_parameter("attachment_pk")],
                "get": operation("List document AI history", "Paginated AI processing history."),
            },
            "/requests/{id}/share-links/": {
                "parameters": [path_parameter("id")],
                "get": operation("List request share links", "Share links the user may manage."),
            },
            "/requests/{id}/share-links/create/": {
                "parameters": [path_parameter("id")],
                "post": operation("Create a request share link", "Created expiring share link.", status="201"),
            },
            "/reports/departments.csv": {
                "get": operation("Export department report", "Department report CSV."),
            },
            "/reports/risks.csv": {
                "get": operation("Export risk report", "Risk report CSV."),
            },
            "/reports/schedules/": {
                "get": operation("List scheduled reports", "Organization scheduled report definitions."),
                "post": operation("Create a scheduled report", "Scheduled report created.", status="201"),
            },
            "/reports/schedules/{id}/": {
                "parameters": [path_parameter("id")],
                "patch": operation("Update a scheduled report", "Scheduled report updated."),
                "delete": operation("Delete a scheduled report", "Scheduled report deleted.", status="204"),
            },
            "/notifications/deliveries/": {
                "get": operation("List notification deliveries", "Notification delivery status."),
            },
            "/notifications/deliveries/{delivery_pk}/retry/": {
                "parameters": [path_parameter("delivery_pk")],
                "post": operation("Retry a notification delivery", "Retry result."),
            },
            "/reminders/": {
                "get": operation("List approval reminders", "Visible reminder history."),
            },
            "/approval-steps/{step_pk}/reminders/": {
                "parameters": [path_parameter("step_pk")],
                "post": operation("Send an approval reminder", "Reminder result."),
            },
            "/auth/token/": {
                "post": operation(
                    "Issue or rotate the current user's API token",
                    "New token secret.",
                    status="201",
                ),
                "delete": operation(
                    "Revoke the current user's API token",
                    "Token revocation result.",
                ),
            },
            "/auth/token/refresh/": {
                "post": operation(
                    "Rotate an access token from a refresh token",
                    "New access and refresh token pair.",
                ),
            },
            "/auth/logout-all/": {
                "post": operation(
                    "Revoke all current access and refresh tokens",
                    "Revocation counts.",
                ),
            },
        }
        schema = {
            "openapi": "3.0.3",
            "info": {
                "title": "DocFlow AI API",
                "version": "1.0.0",
                "description": "Authenticated, organization-scoped document approval API.",
            },
            "servers": [
                {"url": request.build_absolute_uri("/api/v1/")},
                {"url": request.build_absolute_uri("/api/v2/")},
            ],
            "security": [
                {"basicAuth": []},
                {"sessionAuth": []},
                {"tokenAuth": []},
            ],
            "paths": paths,
            "components": {
                "securitySchemes": {
                    "basicAuth": {"type": "http", "scheme": "basic"},
                    "sessionAuth": {"type": "apiKey", "in": "cookie", "name": "sessionid"},
                    "tokenAuth": {"type": "apiKey", "in": "header", "name": "Authorization"},
                },
            },
        }
        return Response(schema)
