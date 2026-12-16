# DocFlow AI Flutter Client

This folder contains the new Flutter client for the existing Django approval platform. It is being built incrementally so each feature can be compared against the backend API and delivered in its own commit.

## Current stage

- Flutter 3.44.0 scaffolded for Android, Web, and Windows.
- Responsive navigation shell for wide and narrow screens.
- Basic authentication using Django HTTP Basic token issuance and DRF token sessions.
- Secure token persistence and profile validation on session restore.
- Authenticated request list/detail flow plus create, edit, submit, and cancel actions.
- Assigned approval inbox with approve, reject, and comment actions.
- Document selector, private attachment uploads, processing/OCR/virus statuses, and authenticated saves.
- Notification center with all/read/unread and type filters, unread counts, live polling refresh, read actions, and delivery preferences.
- Reports dashboard with role-scoped summary metrics, filters, turnaround/SLA analytics, department performance, risk trends, and CSV exports.
- Workspace directory controls with invitations, role changes, deactivation, and password reset actions.
- Scheduled-report execution history and report download history.
- Firebase push registration with notification-open deep links for foreground and launched app states.
- Administration workspace with profile settings, workflow and department visibility, and policy simulation.
- Request detail watcher controls with active watcher lists and per-request notification preferences.
- Global search with suggestions, module/status/risk/date filters, and reusable saved filters.
- Production hardening checks are enforced by the backend for file size, content type, ClamAV, Sentry, and audit exports.

## Run locally

```powershell
cd flutter_app
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8000/api/v1
```

The default matches Django's local `runserver` port. For the Android emulator, use `http://10.0.2.2:8000/api/v1`. A physical device needs the development machine's LAN address, and Django must listen on that interface.

## Pilot verification

Run these checks before a small-company pilot:

```powershell
flutter analyze
flutter test
flutter build apk --release --dart-define=API_BASE_URL=https://your-domain.example/api/v1
```

On a real Android or iOS device, verify login, push permission/token registration, notification tap deep links, offline upload retry, document upload rejection for oversized/invalid files, and role-based administration. Firebase platform configuration files and a reachable HTTPS API are required for device push testing.

See [docs/BACKEND_FRONTEND_MAP.md](docs/BACKEND_FRONTEND_MAP.md) for the staged API comparison and implementation order.
