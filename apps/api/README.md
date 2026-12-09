# DocFlow AI REST API

Base URLs: /api/v1/ and /api/v2/

The v1 and v2 routes currently expose the same stable contract. v1 remains supported for existing clients; v2 is available for clients that want an explicit current-version base URL. A breaking API change must introduce a new version contract and update the OpenAPI schema before v1 is deprecated.

The API uses Django REST Framework and requires an authenticated user with an active account and organization. Request and attachment visibility follows the user's role and organization. Authentication supports sessions, HTTP Basic, and per-user API tokens. Use HTTPS for remote access. Create or rotate an access/refresh pair with POST /api/v1/auth/token/; rotate it with POST /api/v1/auth/token/refresh/; revoke the current session with DELETE /api/v1/auth/token/ or every session with POST /api/v1/auth/logout-all/. Send the access secret in the Authorization header as Token followed by the token.

The OpenAPI 3 schema is available at GET /api/v1/schema/ or GET /api/v2/schema/. The version root lists the available resources and returns the `X-DocFlow-API-Version` response header.

SCIM 2.0 provisioning is exposed under `/scim/v2/organizations/{organization_id}/`. Send an issued SCIM token as a Bearer token. Users and Groups support list, create, update, and deactivation operations; resources are always restricted to the token's organization.

Authenticated API users are limited to 120 requests per minute. Token issue and rotation requests are limited to 5 per hour. OIDC clients start an authorization-code flow with GET /api/v1/auth/sso/{provider_id}/start/ and return to the registered SSO redirect URI after GET /api/v1/auth/sso/callback/ validates the state, nonce, issuer, audience, and ID-token signature.

## Endpoints

| Method | Endpoint | Purpose |
| --- | --- | --- |
| GET, POST | /requests/ | List visible requests or create a draft |
| GET, PATCH | /requests/{id}/ | Read a request or edit the creator's draft |
| POST | /requests/{id}/submit/ | Submit a draft into its approval workflow |
| POST | /requests/{id}/cancel/ | Cancel an eligible request |
| GET | /requests/{id}/archive/ | Download the approved request's final ZIP archive |
| GET | /workflows/, /departments/ | List active organization options |
| GET | /inbox/ | List pending approval steps assigned to the user |
| POST | /inbox/bulk-action/ | Approve, reject, or comment on up to 100 assigned steps |
| POST | /approval-steps/{id}/approve/ | Approve an assigned step |
| POST | /approval-steps/{id}/reject/ | Reject an assigned step |
| POST | /approval-steps/{id}/comment/ | Comment on an assigned step |
| GET | /requests/{id}/timeline/ | Read activity history |
| POST | /requests/{id}/watch/ | Set watching to true or false |
| GET, POST | /requests/{id}/attachments/ | List or upload attachments |
| GET | /attachments/{id}/download/ | Download an authorized attachment |
| GET | /notifications/ | List notifications (status=all, read, or unread) |
| GET | /notifications/updates/ | Poll unread count and newly created notifications for live refresh |
| POST | /notifications/{id}/read/ | Mark one notification as read |
| POST | /notifications/read-all/ | Mark all notifications as read |
| GET, PATCH | /notifications/preferences/ | Read or update the user's preferences |
| POST, DELETE | /auth/token/ | Issue, rotate, or revoke the current user's API token |
| POST | /auth/token/refresh/ | Rotate an access/refresh pair using a refresh token |
| POST | /auth/logout-all/ | Revoke all access and refresh tokens for the current user |
| GET | /auth/sso/{provider_id}/start/ | Return a signed OIDC authorization URL for a registered redirect URI |
| GET | /auth/sso/callback/ | Validate the OIDC callback and redirect with an API token handoff |
| GET | /reports/summary/ | Read request, department, and risk summaries |
| GET | /reports/requests.csv | Export filtered requests to CSV |
| GET | /profile/ | Read the authenticated user's profile |
| PATCH | /profile/contact/ | Update the user's name, phone, or designation |
| GET | /search/ | Search authorized requests, users, departments, documents, and audit logs |
| GET | /search/suggestions/?q=... | Get request title or number suggestions |
| GET | /audit-logs/ | Browse organization audit events (organization admins and auditors) |
| GET | /audit-logs/verify/ | Verify the organization audit hash chain |
| GET | /requests/{id}/audit/ | Read audit events for an authorized request |
| GET | /requests/{id}/discussion/ | List request discussion threads |
| POST | /requests/{id}/discussion/comments/ | Add a discussion comment; message supports @username mentions |
| GET, POST | /requests/{id}/discussion/{comment_id}/replies/ | Read or add replies to a comment |
| POST | /requests/{id}/discussion/{comment_id}/delete/ | Soft-delete your own comment (or an org admin can remove it) |
| GET | /delegations/ | List organization approval delegations |
| POST | /delegations/create/ | Create a delegation using eligible organization users and a valid date range |
| POST | /delegations/{id}/deactivate/ | Deactivate a delegation as its delegator or an org admin |
| GET | /delegation-candidates/ | List eligible users for approval delegation |
| GET | /policies/ | Read organization approval policy rules |
| GET | /policy-evaluations/ | Read paginated policy evaluation history; optional request_id filter |
| POST | /policies/simulate/ | Simulate policy conditions without changing a request or policy |
| GET, POST | /webhooks/ | List or create organization-scoped webhook endpoints |
| PATCH, DELETE | /webhooks/{id}/ | Update or remove a webhook endpoint |
| GET | /webhooks/deliveries/ | Review webhook delivery attempts and failures |
| GET | /requests/{id}/watchers/ | List active watchers on an authorized request |
| GET, PATCH | /requests/{id}/watch/preferences/ | Read or update your watcher notification settings |
| GET | /requests/{id}/certificate/ | Read the approved request's certificate metadata |
| GET | /requests/{id}/certificate.pdf/ | Download the approved request's certificate |
| GET | /attachments/{id}/versions/ | List authorized document versions |
| GET | /attachments/{id}/versions/{version_id}/compare/ | Compare historical extracted text with the current text |
| GET | /attachments/{id}/versions/{version_id}/download/ | Download an authorized historical file version |
| POST | /attachments/{id}/versions/{version_id}/restore/ | Restore a version on your own draft request; include a reason |
| PATCH | /attachments/{id}/manual-correction/ | Save corrected OCR or extracted text |
| POST | /attachments/{id}/reprocess-ai/ | Re-run AI analysis using the available corrected/extracted text |
| GET | /attachments/{id}/ai-history/ | List paginated AI processing runs |
| GET | /attachments/{id}/ai-history/{history_id}/ | Read one AI run's result |
| GET | /requests/{id}/share-links/ | List share links you are allowed to manage |
| POST | /requests/{id}/share-links/create/ | Create an expiring share link for an approved request |
| POST | /requests/{id}/share-links/{link_id}/revoke/ | Revoke a request share link |
| GET | /share/{token}/summary/ | Public approved-request summary, subject to link permissions |
| GET | /share/{token}/archive/ | Download the public archive when enabled by the link |
| GET | /reports/departments.csv | Export a filtered department summary |
| GET | /reports/risks.csv | Export a filtered risk summary |
| GET | /reports/analytics.csv | Export turnaround and SLA analytics as CSV |
| GET | /requests/{id}/approval-actions/ | Read paginated approval action history |
| GET | /notifications/deliveries/ | Review your notification delivery status |
| POST | /notifications/deliveries/{id}/retry/ | Retry one of your eligible failed email deliveries |
| GET | /reminders/ | Read reminder history visible through your request access |
| POST | /approval-steps/{id}/reminders/ | Send a reminder for a current pending step you can access |

Request lists accept status, category, priority, q, date_from, and date_to filters. Results are paginated with page and page_size; page_size is capped at 100.

Draft creation accepts JSON fields title, category, priority, description, department, and workflow. File uploads use multipart/form-data with the file field. Rejections require a non-empty comment.
