# Builds one installable APK to share directly (WhatsApp, Drive) with testers, outside Google Play.
#   Needs the same as build-release.ps1: android\key.properties and release.json (the deployed https backend).
#   Output: dist\subul-<version>.apk, a universal APK (every phone CPU in one file, about 20-30 MB).
# Testers must allow "install unknown apps" for WhatsApp or their file manager.
# Signed with the upload key. Once the app is on Google Play (Play re-signs it with its own key), testers must
# uninstall this APK before installing from Play: Android refuses an update signed with another key.
$ErrorActionPreference = 'Continue'
$App = Split-Path -Parent $PSScriptRoot
Set-Location $App
$log = Join-Path $App 'build-apk.log'
function Log($m) { $line = "=== $(Get-Date -Format 'HH:mm:ss') $m"; $line | Out-File -FilePath $log -Append -Encoding utf8; Write-Host $line }
"=== started $(Get-Date)" | Out-File -FilePath $log -Encoding utf8

if (-not (Test-Path 'android\key.properties')) { Log 'FAILED: android\key.properties missing: run make-upload-key.bat first'; exit 1 }
if (-not (Test-Path 'release.json')) { Log 'FAILED: release.json missing: copy release.example.json to release.json and fill it in'; exit 1 }
$cfg = Get-Content 'release.json' -Raw | ConvertFrom-Json
if (-not ($cfg.API_BASE_URL -like 'https://*')) { Log 'FAILED: API_BASE_URL in release.json must be the https address of the deployed backend'; exit 1 }
if ($cfg.DEV_LOGIN -ne 'false') { Log 'FAILED: DEV_LOGIN must be "false" in release.json'; exit 1 }
if (-not $cfg.GOOGLE_SERVER_CLIENT_ID -or $cfg.GOOGLE_SERVER_CLIENT_ID -like '<*') { Log 'WARNING: no Google web client id: browsing works, but signing in (suggest, admin) will say it is not ready' }

# Gradle needs a JDK: the same one the backend tests use (17 or 21 from %USERPROFILE%\.jdks).
$jdk = Get-ChildItem (Join-Path $env:USERPROFILE '.jdks') -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '(^|-)(17|21)\.' -and (Test-Path (Join-Path $_.FullName 'bin\java.exe')) } | Select-Object -First 1
if (-not $jdk) { Log 'FAILED: no JDK 17/21 in %USERPROFILE%\.jdks'; exit 1 }
$env:JAVA_HOME = $jdk.FullName
$env:PATH = "$(Join-Path $jdk.FullName 'bin');$env:PATH"
$env:ANDROID_HOME = Join-Path $env:USERPROFILE '.subul-tools\android-sdk'

$version = ((Get-Content 'pubspec.yaml') | Where-Object { $_ -match '^version:' }) -replace '^version:\s*', ''
$flutter = Join-Path $env:USERPROFILE '.subul-tools\sdk\flutter\bin\flutter.bat'
if (-not (Test-Path $flutter)) { Log 'FAILED: Flutter not installed: run flutter-check.bat first'; exit 1 }
Log "building APK $version against $($cfg.API_BASE_URL)"
& $flutter build apk --release --dart-define-from-file=release.json --obfuscate --split-debug-info=build\symbols *>> $log
if ($LASTEXITCODE -ne 0) { Log 'FAILED: flutter build (see build-apk.log)'; exit 1 }

New-Item -ItemType Directory -Force -Path 'dist' | Out-Null
$name = "subul-$($version -replace '\+', '-build')" + '.apk'
Copy-Item 'build\app\outputs\flutter-apk\app-release.apk' (Join-Path 'dist' $name) -Force
$mb = [math]::Round((Get-Item (Join-Path 'dist' $name)).Length / 1MB, 1)
Log "DONE: dist\$name ($mb MB). Send it as a document in WhatsApp; testers tap it to install."
