# DocFlow AI project audit

Audit date: 2026-12-08

## Scope

This audit covers the repository structure, Django configuration, deployment files, document-processing path, API surface, tests, and project documentation. It is a static audit; runtime checks are limited by the local environment described below.

## Baseline validation

| Check | Result |
| --- | --- |
| `git status` | Clean at audit start |
| Python compilation | Passed with `python -m compileall` |
| `python manage.py check` | Blocked: Django is not installed in the active interpreter |
| `python manage.py check --deploy` | Blocked by the same missing Django dependency |
| `python manage.py test` | Blocked by the same missing Django dependency |
| `python manage.py makemigrations --check --dry-run` | Blocked by the same missing Django dependency |
| `docker compose config -q` | Blocked: Docker is not installed on this machine |
| Test implementation | No real test methods found; app `tests.py` files are placeholders |

The blocked checks must be rerun after installing the project dependencies and making Docker available.

## Critical issues

### 1. Production settings are contradictory

`config/settings/prod.py` contains two production configuration blocks. The second block overrides the first and leaves `SECURE_SSL_REDIRECT=False` and HSTS disabled by default, despite the earlier block enabling them. This makes the effective production security posture ambiguous and weaker than the file suggests.

### 2. The active Docker deployment cannot provide the AI service

The active `docker-compose.yml` defines `db`, `redis`, `web`, Celery worker, Celery beat, and Nginx, but no `ai_service`. The Django configuration expects an AI endpoint, while `.env.example` uses both `ai_service` and `ai-service` spellings in different sections. AI processing will therefore fail in the active Compose deployment unless the service is added and the hostname is made consistent.

### 3. Nginx configuration paths are broken

Compose mounts `./deploy/nginx/nginx.conf`, but that file does not exist. `deploy/nginx/conf.d` is a single file containing the global Nginx configuration rather than a `*.conf` server file. The actual server block is in the unrelated root file `docflow_ai.conf`, which Compose does not mount. Nginx startup and static/media proxying need to be corrected together.

### 4. Required runtime dependencies are missing from the root requirements

The Django application imports packages that are not declared in `requirements.txt`:

- `requests` from `apps/documents/services/ai_client.py`
- `fitz` / PyMuPDF from `apps/documents/services/pdf_extractor.py`
- `pytesseract` from `apps/documents/services/ocr_service.py`
- `pdf2image` from `apps/documents/services/ocr_service.py`

The current container build or a clean local install can therefore fail before the application is usable.

### 5. Uploaded documents are publicly reachable through media storage

The deployment exposes `/media/` directly from Nginx, while uploaded files are stored under predictable request-based paths. This bypasses Django’s organization and role authorization for anyone who obtains or guesses a media URL. Approval documents and historical versions should be downloaded through an authorized Django/API endpoint, with private object storage or an internal media location in production.

## Functional correctness issues

### 6. Supported file types do not match the processing path

The upload form accepts PDF, JPG, JPEG, PNG, DOC, and DOCX. However, the interactive extraction helper in `apps/documents/views.py` only processes PDFs and explicitly rejects images. DOC/DOCX files are accepted but have no extraction implementation, so AI analysis cannot run for them. The shared document processor already has a different image path, which should become the single source of truth.

### 7. Replacement uploads are not validated server-side

`DocumentReplaceForm` uses an HTML `accept` attribute but does not validate extension, MIME/content type, or organization-specific size and extension limits. `replace_attachment_file()` saves the new file directly. Client-side `accept` is not a security control.

### 8. Document/OCR/AI work is synchronous in web requests

Upload, OCR, and AI processing run inside the request/response path. A scanned multi-page PDF or an unavailable AI service can make the web request slow or fail. Celery is already present and should own extraction/AI jobs with explicit processing states, retries, and idempotency.

## Quality and maintenance gaps

### 9. The automated test suite is effectively empty

Each application has a placeholder `tests.py`, but no test cases or test methods. The highest-value initial coverage is organization isolation, role permissions, workflow transitions, delegation, file validation, public share expiry, API authentication, and certificate/report access.

### 10. Environment and documentation files are inconsistent

`.env.example` contains multiple concatenated environment variants, a stray `python manage.py run_sla_monitor` command, local credentials, and production placeholders in one file. `README.md` is empty while `READMEnew.md` contains the main documentation, and several generated documentation packages duplicate the same content. A clean quick-start README and separate `.env.example` / production deployment example will reduce setup errors.

### 11. No repository quality gates are configured

There is no visible CI workflow, formatter/linter configuration, or dependency lock file. Add a repeatable check for compilation, Django system checks, migrations, tests, formatting, and security-sensitive configuration.

## Recommended enhancement sequence

Each item should be implemented and committed independently:

1. `fix(config): normalize environment and production security settings`
2. `fix(deploy): repair Docker AI service and Nginx wiring`
3. `fix(deps): declare document-processing runtime dependencies`
4. `fix(security): protect media downloads and harden upload validation`
5. `fix(documents): unify PDF and image extraction behavior`
6. `feat(documents): move OCR and AI processing to idempotent Celery jobs`
7. `test: add authorization and workflow regression coverage`
8. `docs: replace duplicated setup documentation with a reliable quick start`
9. `ci: add automated checks for every pull request`

The first four are release-blocking reliability/security work. Product enhancements such as richer analytics, workflow versioning, real-time notifications, external storage, and mobile clients should follow after this baseline is stable.

