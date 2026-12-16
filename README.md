# DocFlow AI Approval Platform

DocFlow AI is a Django-based, multi-organization document approval platform. Users submit approval requests with supporting documents, workflows route them to approvers, and the processing pipeline extracts text, analyzes risk, and records an audit trail.

## Architecture

- Django web application and server-rendered UI
- PostgreSQL for application data
- Redis for caching and Celery message transport
- Celery worker and beat services for background document and notification jobs
- FastAPI service for document analysis and AI-related processing
- Nginx for the public HTTP entry point and static assets

Redis 7+ is required for the Celery worker health checks and control commands. The
Compose configuration supplies Redis 7; older local Windows Redis builds may accept
basic connections but are not supported for this application.

The production-style Compose stack is defined in [`docker-compose.yml`](docker-compose.yml). The local Django entry point uses `config.settings.dev`; container deployment uses the settings value supplied by `.env`.

## Main capabilities

- Organization, department, user, and role management
- Approval requests, reusable templates, workflows, policies, branching, delegation, and escalation
- PDF, image, DOC, and DOCX document processing
- OCR, extracted text, risk analysis, confidence thresholds, and human review queues
- Private document downloads, quarantine/scanning hooks, versioning, and duplicate detection
- Audit logs, notifications, reports, search, webhooks, SSO/SCIM, and API versioning
- Liveness, readiness, metrics, tracing, and operational health endpoints

## Repository map

| Path | Purpose |
| --- | --- |
| `apps/` | Django domain applications and services |
| `config/` | Settings, URL routing, WSGI/ASGI, Celery configuration |
| `ai_service/` | FastAPI document analysis service |
| `deploy/` | Container entrypoint and Nginx configuration |
| `templates/`, `static/` | Server-rendered UI and frontend assets |
| `.env.example` | Environment variable template |
| `docx/` | Curated project manuals and handover documents |
| `docflow_ai_readme_package/` | Detailed Markdown/PDF documentation package |

## Quick start with Docker

Prerequisites: Docker Desktop with Compose support.

```powershell
Copy-Item .env.example .env
docker compose config
docker compose up --build
```

The web container waits for PostgreSQL, runs migrations, collects static files, and starts Gunicorn automatically. Open `http://localhost/` after the services become healthy.

The Compose AI service is also exposed on `http://127.0.0.1:8001` for local smoke checks. Verify it with `Invoke-WebRequest http://127.0.0.1:8001/health/`; the response must contain `"status":"ok"`. The application readiness and deep-health checks validate this payload, so a different process on port 8001 is reported as unhealthy.

For a local-only Django run, create a virtual environment, install `requirements.txt`, copy `.env.example` to `.env`, and use the development settings:

```powershell
py -3.12 -m venv .venv
\.venv\Scripts\Activate.ps1
python -m pip install -r requirements.txt
$env:DJANGO_SETTINGS_MODULE = "config.settings.dev"
python manage.py migrate
python manage.py runserver
```

Run PostgreSQL, Redis, and the AI service separately when using this local mode. Set the database values in `.env` to match your machine. The local PostgreSQL instance used during development here listens on port `5433`; Docker PostgreSQL uses its internal default port `5432`.

Start the AI service from the repository root with `python -m uvicorn main:app --app-dir ai_service --host 0.0.0.0 --port 8001`. Local Redis must be Redis 7 or newer; the old Windows Redis 3.x build is not supported.

Example local database values:

```dotenv
DATABASE_NAME=docflow_ai
DATABASE_USER=docflow_user
DATABASE_PASSWORD=replace-with-your-local-password
DATABASE_HOST=127.0.0.1
DATABASE_PORT=5433
REDIS_URL=redis://127.0.0.1:6379/0
CELERY_BROKER_URL=redis://127.0.0.1:6379/0
CELERY_RESULT_BACKEND=redis://127.0.0.1:6379/1
AI_SERVICE_URL=http://127.0.0.1:8001
```

Create the `docflow_user` role and `docflow_ai` database before running `python manage.py migrate`. Do not commit `.env` or real credentials.

## Useful endpoints

- Web application: `/`
- API v1: `/api/v1/`
- API v2: `/api/v2/`
- SCIM: `/scim/`
- Liveness: `/health/live/`
- Readiness: `/health/ready/`
- Metrics: `/health/metrics/`
- AI service health inside Compose: `http://ai_service:8001/health/`

## Validation

```powershell
python -m compileall -q apps config ai_service
python manage.py check
python manage.py check --deploy
python manage.py makemigrations --check --dry-run
python manage.py test --noinput
python -m pip check
```

The same checks run in [`.github/workflows/ci.yml`](.github/workflows/ci.yml). They require the Python dependencies and PostgreSQL/Redis settings used by the test environment.

The deployment-readiness workflow in [`.github/workflows/deployment-readiness.yml`](.github/workflows/deployment-readiness.yml) additionally validates the Compose file, builds the web and AI images, starts the complete stack, and verifies the public liveness/readiness endpoints. It uses an isolated CI environment and does not contain production credentials.

## Documentation

- [Project audit](PROJECT_AUDIT.md)
- [Project status and future scope](PROJECT_STATUS_AND_FUTURE_SCOPE.md)
- [Documentation index](README_INDEX.md)
- [User manual](USER_MANUAL.md)
- [Admin manual](ADMIN_MANUAL.md)
- [Workflow guide](WORKFLOW_GUIDE.md)
- [Detailed documentation package](docflow_ai_readme_package/README_03_COMBINED_FULL_PROJECT.md)

## Contribution and commit structure

Keep changes small and independently reviewable. Use one conventional commit per logical update, for example:

```text
feat(documents): add image OCR processing
fix(security): protect document downloads
test(organizations): cover tenant isolation
docs: update deployment quick start
```

For security-sensitive changes, add or update regression tests before moving to the next feature.
