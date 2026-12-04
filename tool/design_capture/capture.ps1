# Takes screenshots of every screen (phone and wide/web sizes) for design reviews.
# Output: ..\..\..\design-capture\*.png (next to the two projects). Log: design-capture.log in the app folder.
$ErrorActionPreference = 'Continue'
$App = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
Set-Location $App
$log = Join-Path $App 'design-capture.log'
$out = Join-Path (Split-Path -Parent $App) 'design-capture'
"=== started $(Get-Date)" | Out-File -FilePath $log -Encoding utf8
$flutter = Join-Path $env:USERPROFILE '.subul-tools\sdk\flutter\bin\flutter.bat'
if (-not (Test-Path $flutter)) { "FAILED: run flutter-check.bat first" | Out-File $log -Append; exit 1 }
if (Test-Path $out) { Remove-Item -Recurse -Force $out }
$env:SUBUL_CAPTURE_DIR = $out
$env:CI = 'true'
& $flutter test tool/design_capture --dart-define=DEV_LOGIN=false *>> $log
"=== exit $LASTEXITCODE; $((Get-ChildItem $out -Filter *.png -ErrorAction SilentlyContinue).Count) images in $out" | Out-File -FilePath $log -Append -Encoding utf8
