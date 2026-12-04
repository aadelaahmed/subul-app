# Builds a debug APK to check that the Android side compiles (Gradle, plugins, manifest, resources).
# flutter-check.bat only analyzes and tests Dart; this catches native build problems.
# Output: build\app\outputs\flutter-apk\app-debug.apk. Log: build-debug.log.
$ErrorActionPreference = 'Continue'
$App = Split-Path -Parent $PSScriptRoot
Set-Location $App
$log = Join-Path $App 'build-debug.log'
function Log($m) { $line = "=== $(Get-Date -Format 'HH:mm:ss') $m"; $line | Out-File -FilePath $log -Append -Encoding utf8; Write-Host $line }
"=== started $(Get-Date)" | Out-File -FilePath $log -Encoding utf8

$jdk = Get-ChildItem (Join-Path $env:USERPROFILE '.jdks') -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '(^|-)(17|21)\.' -and (Test-Path (Join-Path $_.FullName 'bin\java.exe')) } | Select-Object -First 1
if (-not $jdk) { Log 'FAILED: no JDK 17/21 in %USERPROFILE%\.jdks'; exit 1 }
$env:JAVA_HOME = $jdk.FullName
$env:PATH = "$(Join-Path $jdk.FullName 'bin');$env:PATH"
$env:ANDROID_HOME = Join-Path $env:USERPROFILE '.subul-tools\android-sdk'
$env:CI = 'true'

$flutter = Join-Path $env:USERPROFILE '.subul-tools\sdk\flutter\bin\flutter.bat'
if (-not (Test-Path $flutter)) { Log 'FAILED: Flutter not installed: run flutter-check.bat first'; exit 1 }
Log 'flutter build apk --debug'
& $flutter build apk --debug *>> $log
if ($LASTEXITCODE -ne 0) { Log 'FAILED: flutter build (see build-debug.log)'; exit 1 }
Log 'DONE: build\app\outputs\flutter-apk\app-debug.apk'
