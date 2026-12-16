param(
    [switch]$SkipFlutter,
    [string]$ApiBaseUrl = "https://example.invalid/api/v1"
)

$ErrorActionPreference = "Stop"
$projectRoot = Split-Path -Parent $PSScriptRoot
$python = Join-Path $projectRoot ".venv\Scripts\python.exe"

if (-not (Test-Path $python)) {
    $python = "python"
}

Push-Location $projectRoot
try {
    & $python manage.py check --deploy
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    & $python manage.py launch_gate --json
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    if (-not $SkipFlutter) {
        Push-Location (Join-Path $projectRoot "flutter_app")
        try {
            flutter pub get
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            flutter analyze
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            flutter test
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            flutter build web --release --dart-define="API_BASE_URL=$ApiBaseUrl"
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
            flutter build apk --release --dart-define="API_BASE_URL=$ApiBaseUrl"
            if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
        }
        finally {
            Pop-Location
        }
    }
}
finally {
    Pop-Location
}
