# Backend to Flutter Frontend Map

The existing backend is Django and exposes versioned APIs from `config/urls.py`:

- API v1: `/api/v1/` (stable compatibility contract)
- API v2: `/api/v2/` (current alias of the same contract)
- OpenAPI schema: `/api/v1/schema/` or `/api/v2/schema/`
- Health endpoint: `/health/`

The Flutter client uses `API_BASE_URL` through `--dart-define` and defaults to `http://127.0.0.1:8000/api/v1`, matching Django's local `runserver` port.

## Feature comparison

| Backend capability | API surface | Flutter stage |
| --- | --- | --- |
| Authentication | `POST auth/token/` with Basic auth, then `GET profile/` with `Token` auth | Implemented in the current auth commit |
| Profile and organization context | `GET profile/`, `PATCH profile/contact/` | Later: session profile |
| Requests | `GET/POST requests/`, `PATCH requests/{id}/`, detail, submit, cancel, watch, watcher preferences | List/detail, lifecycle actions, watcher controls, and per-request notification preferences implemented across the requests commits |
| Workflows and departments | `GET workflows/`, `GET departments/` | After request flow |
| Approval inbox | `GET inbox/`, approve, reject, comment, bulk action | Inbox and single-step actions implemented in the current approvals commit; bulk actions next |
| Documents | Attachments, secure download, OCR/AI processing, virus scan status | Selector, upload, status, and secure save implemented in the current documents commit; versions next |
| Notifications | Notification list (`status` and `notification_type` filters), updates polling, read state, preferences | Center, unread count, live polling refresh, read actions, and preference controls implemented in the current notifications commit |
| Reports | Summary, analytics CSV, request CSV, risk and department exports | Dashboard, role-scoped filters, turnaround/SLA metrics, department performance, risk trends, and CSV saves implemented in the current reports commit |
| Search and saved filters | Search, suggestions, saved filters | Global module search, suggestions, filters, saved-filter apply/create/delete implemented in the current search commit |
| Audit and activity | Timeline, audit logs, audit export | Audit stage |
| Policies and delegation | Policies, simulation, delegations, watchers | Profile settings, workflow/department visibility, and policy simulation implemented in the current admin commit; delegations and watchers next |
| Certificates and sharing | Certificate metadata/download, share links and archives | Reports stage |
| Integrations | Webhooks, identity providers, SCIM tokens | Integrations stage |

## Commit order

1. `feat(flutter): scaffold responsive client foundation` — completed.
2. `feat(flutter-auth): connect token login and session handling` — completed.
3. `feat(flutter-requests): add request list and detail flow` — completed.
4. `feat(flutter-requests): add request creation and lifecycle actions` — completed.
5. `feat(flutter-approvals): add approval inbox actions` — completed.
6. `feat(flutter-documents): add attachment upload and processing state` — completed.
7. `feat(flutter-notifications): add notification center and preferences` — completed.
8. `feat(flutter-reports): add analytics and export actions` — completed.
9. `feat(flutter-admin): add workflows, policies, departments, and settings` — completed; delegation management is also implemented.
10. `feat(flutter-requests): add request watchers and notification preferences` — completed.
11. `feat(flutter-search): add global search and saved filters` — current stage.

Each feature commit should include its API model, client method, loading/error/empty states, responsive UI, and widget tests before moving to the next stage.
