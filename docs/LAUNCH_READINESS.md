# Public Launch Readiness

The repository can be launched publicly only after the launch gate and staging
evidence are green. Passing unit tests alone is not a public-launch approval.

## Automated gate

Run from the repository root in a production-like environment:

```powershell
python manage.py check --deploy
python manage.py launch_gate --json
```

The gate fails if deployment readiness or deep health reports a non-green
critical check. It validates PostgreSQL, Redis 7+, the AI service health payload,
Celery worker, Celery Beat configuration/runtime, SMTP, storage, disk, backups,
security settings, and maintenance mode.

The combined local gate also validates Flutter dependencies, analysis, tests,
web release output, and Android release output:

```powershell
.\scripts\launch-gate.ps1 -ApiBaseUrl https://api.example.com/api/v1
```

Use `-SkipFlutter` only when Flutter is unavailable on the host. That is not a
launch approval; the CI Flutter job must still pass.

## Staging evidence required

- Deploy with `config.settings.prod`, PostgreSQL, Redis 7+, Celery worker, Celery
  Beat, SMTP, HTTPS, private media storage, backups, and monitoring enabled.
- Verify `/health/live/`, `/health/ready/`, and `/health/deep/` from the staging
  entry point. `/health/deep/` must report every component as `HEALTHY`.
- Complete the golden path: login, create request, upload document, submit,
  approve, and verify audit history.
- Run the approved load/stress profile and record latency, error rate, queue
  depth, database saturation, and recovery behavior.
- Run dependency/security scans, accessibility checks, and real-device Flutter
  checks for the supported Android/iOS or web targets.
- Complete role-based user acceptance testing for requester, approver, auditor,
  and organization administrator.
- Either complete the remaining frontend feature work or record an explicit
  launch-scope exclusion for each deferred feature.
