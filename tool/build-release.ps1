# Builds the Google Play bundle (.aab) for upload.
#   Needs: android\key.properties (make-upload-key.bat) and release.json (copy release.example.json
#   and fill in the real server address and Google web client id).
#   Output: dist\subul-<version>.aab, plus build\symbols for reading crash stacks of the obfuscated build.
# Bump `version:` in pubspec.yaml before each upload: Play refuses a build number it has seen.
$ErrorActionPreference = 'Continue'
$App = Split-Path -Parent $PSScriptRoot
Set-Location $App
$log = Join-Path $App 'build-release.log'
function Log($m) { $line = "=== $(Get-Date -Format 'HH:mm:ss') $m"; $line | Out-File -FilePath $log -Append -Encoding utf8; Write-Host $line }
"=== started $(Get-Date)" | Out-File -FilePath $log -Encoding utf8

if (-not (Test-Path 'android\key.properties')) { Log 'FAILED: android\key.properties missing: run make-upload-key.bat first'; exit 1 }
if (-not (Test-Path 'release.json')) { Log 'FAILED: release.json missing: copy release.example.json to release.json and fill it in'; exit 1 }
$cfg = Get-Content 'release.json' -Raw | ConvertFrom-Json
if (-not ($cfg.API_BASE_URL -like 'https://*')) { Log 'FAILED: API_BASE_URL in release.json must be the https address of the deployed backend'; exit 1 }
if ($cfg.DEV_LOGIN -ne 'false') { Log 'FAILED: DEV_LOGIN must be "false" in release.json'; exit 1 }
if (-not $cfg.GOOGLE_SERVER_CLIENT_ID -or $cfg.GOOGLE_SERVER_CLIENT_ID -like '<*') { Log 'WARNING: no Google web client id: Google sign-in will say it is not ready' }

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
Log "building $version against $($cfg.API_BASE_URL)"
& $flutter build appbundle --release --dart-define-from-file=release.json --obfuscate --split-debug-info=build\symbols *>> $log
if ($LASTEXITCODE -ne 0) { Log 'FAILED: flutter build (see build-release.log)'; exit 1 }

New-Item -ItemType Directory -Force -Path 'dist' | Out-Null
$name = "subul-$($version -replace '\+', '-build')" + '.aab'
Copy-Item 'build\app\outputs\bundle\release\app-release.aab' (Join-Path 'dist' $name) -Force
Log "DONE: dist\$name (upload it in Play Console > Testing)"
