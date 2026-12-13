# Builds the web version of the app (NEXT-TASKS N25) and copies it into the backend, which serves it at /app/.
#   build-web.bat       release: against release.json (the deployed https backend, the Google web client id), copied
#                       into ..\subul-backend\src\main\resources\static\app: commit it with the backend and deploy.
#   build-web.bat dev   laptop test: dev login on, copied into the running laptop server's target\test-classes (never
#                       committed); open http://127.0.0.1:8080/app/ .
# CanvasKit (Flutter's drawing engine, ~37 MB) is not copied: the page loads it from Google's CDN (www.gstatic.com),
# Flutter's default. The rest is ~6 MB (the app's code ~3.6 MB, the Arabic fonts ~2.4 MB).
# Google sign-in on the web needs the server's address in the Web OAuth client's "Authorized JavaScript origins".
param([string]$Mode = '')
$ErrorActionPreference = 'Continue'
$App = Split-Path -Parent $PSScriptRoot
Set-Location $App
$log = Join-Path $App 'build-web.log'
function Log($m) { $line = "=== $(Get-Date -Format 'HH:mm:ss') $m"; $line | Out-File -FilePath $log -Append -Encoding utf8; Write-Host $line }
"=== started $(Get-Date)" | Out-File -FilePath $log -Encoding utf8
$dev = $Mode -eq 'dev'
$backend = Join-Path (Split-Path -Parent $App) 'subul-backend'
if (-not (Test-Path $backend)) { Log "FAILED: the backend is not next to the app ($backend)"; exit 1 }
$flutter = Join-Path $env:USERPROFILE '.subul-tools\sdk\flutter\bin\flutter.bat'
if (-not (Test-Path $flutter)) { Log 'FAILED: Flutter not installed: run flutter-check.bat first'; exit 1 }

if ($dev) {
    $defines = @('--dart-define=DEV_LOGIN=true')
    # The laptop server (scripts\run-scenarios.ps1) runs with the test classpath, where target\test-classes comes first.
    $target = Join-Path $backend 'target\test-classes\static\app'
    if (-not (Test-Path (Join-Path $backend 'target\test-classes'))) { Log 'FAILED: start the laptop server once first (target\test-classes is missing)'; exit 1 }
    Log 'building the web app for a laptop test (dev login on)'
} else {
    if (-not (Test-Path 'release.json')) { Log 'FAILED: release.json missing: copy release.example.json to release.json and fill it in'; exit 1 }
    $cfg = Get-Content 'release.json' -Raw | ConvertFrom-Json
    if (-not ($cfg.API_BASE_URL -like 'https://*')) { Log 'FAILED: API_BASE_URL in release.json must be the https address of the deployed backend'; exit 1 }
    if ($cfg.DEV_LOGIN -ne 'false') { Log 'FAILED: DEV_LOGIN must be "false" in release.json'; exit 1 }
    if (-not $cfg.GOOGLE_SERVER_CLIENT_ID -or $cfg.GOOGLE_SERVER_CLIENT_ID -like '<*') { Log 'WARNING: no Google web client id: browsing works, but signing in will say it is not ready' }
    $defines = @('--dart-define-from-file=release.json')
    $target = Join-Path $backend 'src\main\resources\static\app'
    Log "building the web app against $($cfg.API_BASE_URL)"
}

& $flutter build web --release --base-href /app/ @defines *>> $log
if ($LASTEXITCODE -ne 0) { Log 'FAILED: flutter build web (see build-web.log)'; exit 1 }

if (Test-Path $target) { Remove-Item -Recurse -Force $target }
New-Item -ItemType Directory -Force -Path $target | Out-Null
Get-ChildItem 'build\web' | Where-Object { $_.Name -ne 'canvaskit' } | ForEach-Object { Copy-Item $_.FullName $target -Recurse -Force }
$mb = [math]::Round(((Get-ChildItem $target -Recurse -File | Measure-Object Length -Sum).Sum) / 1MB, 1)
if ($dev) {
    Log "DONE: $target ($mb MB). Open http://127.0.0.1:8080/app/ (no restart needed)."
} else {
    Log "DONE: $target ($mb MB). Commit it with the backend (zz-git-save) and deploy; the app is then at https://<server>/app/."
}
