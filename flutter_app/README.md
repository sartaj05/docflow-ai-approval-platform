# DocFlow AI Flutter Client

This folder contains the new Flutter client for the existing Django approval platform. It is being built incrementally so each feature can be compared against the backend API and delivered in its own commit.

## Current stage

- Flutter 3.44.0 scaffolded for Android, Web, and Windows.
- Responsive navigation shell for wide and narrow screens.
- Dashboard foundation with backend integration plan.
- Placeholder destinations for requests, approvals, documents, and additional features.
- No authentication or API calls are connected yet.

## Run locally

```powershell
cd flutter_app
flutter run -d chrome --dart-define=API_BASE_URL=http://127.0.0.1:8010/api/v1
```

For the Android emulator, use `http://10.0.2.2:8010/api/v1`. A physical device needs the development machine's LAN address, and Django must listen on that interface.

See [docs/BACKEND_FRONTEND_MAP.md](docs/BACKEND_FRONTEND_MAP.md) for the staged API comparison and implementation order.
