# Runs the on-device tests (integration_test/) on a connected Android emulator or phone in several shapes:
# screen size and density, light and dark, normal and the largest text, portrait and landscape.
#   Needs: a booted emulator (or a phone with USB debugging) and the backend in dev mode with the demo data:
#          subul-backend\run-scenarios.bat seed -KeepRunning
#   Usage: tool\device-matrix.ps1 [-Device emulator-5554] [-Only small,tablet]
#   Output: device-matrix.log (everything) and device-matrix-report.md (one line per shape).
# The device is put back to its own size, density, theme, text size and rotation at the end.
param(
    [string]$Device = '',
    [string[]]$Only = @()
)
$ErrorActionPreference = 'Continue'
$App = Split-Path -Parent $PSScriptRoot
Set-Location $App
$log = Join-Path $App 'device-matrix.log'
$report = Join-Path $App 'device-matrix-report.md'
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
$adb = Join-Path $env:ANDROID_HOME 'platform-tools\adb.exe'
if (-not (Test-Path $flutter)) { Log 'FAILED: Flutter not installed: run flutter-check.bat first'; exit 1 }

if (-not $Device) {
    $Device = (& $adb devices | Select-String -Pattern '^(\S+)\s+device$' | Select-Object -First 1).Matches.Groups[1].Value
}
if (-not $Device) { Log 'FAILED: no device: start an emulator or plug in a phone with USB debugging'; exit 1 }
function Shell([string]$cmd) { & $adb -s $Device shell $cmd 2>&1 | Out-Null }
$release = (& $adb -s $Device shell getprop ro.build.version.release).Trim()
$sdk = (& $adb -s $Device shell getprop ro.build.version.sdk).Trim()
Log "device $Device, Android $release (API $sdk)"

# The backend must answer at 10.0.2.2:8080 from the emulator (127.0.0.1:8080 on this computer).
try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 5 'http://127.0.0.1:8080/actuator/health' | Out-Null }
catch { Log 'FAILED: no backend on 127.0.0.1:8080: run subul-backend\run-scenarios.bat seed -KeepRunning'; exit 1 }

# Install once and allow notifications, so Android 13+ does not cover the app with its permission dialog.
Log 'building and installing the debug app'
& $flutter build apk --debug *>> $log
& $adb -s $Device install -r 'build\app\outputs\flutter-apk\app-debug.apk' *>> $log
Shell 'pm grant app.subul.subul android.permission.POST_NOTIFICATIONS'

# name, size (px), density (dpi), night (yes/no), font scale, rotation (0 portrait, 1 landscape), what it stands for
$shapes = @(
    @('phone', '', '', 'no', '1.0', '0', 'the emulator as it is (a 6.3" phone)'),
    @('small', '720x1280', '320', 'yes', '1.3', '0', '360x640 dp, dark, larger text (a common budget phone)'),
    @('smallest', '480x854', '240', 'no', '2.0', '0', '320x569 dp, largest text (old small phones, iPhone SE size)'),
    @('tablet', '1600x2560', '320', 'yes', '1.0', '0', '800x1280 dp, dark (a 10" tablet)'),
    @('landscape', '', '', 'no', '1.3', '1', 'the phone turned sideways')
)
# Pick shapes into a list: piping an array of arrays through Where-Object unrolls a single match into its fields.
$Only = @($Only | ForEach-Object { $_ -split ',' } | Where-Object { $_ })
if ($Only.Count -gt 0) {
    $picked = New-Object System.Collections.ArrayList
    foreach ($s in $shapes) { if ($Only -contains $s[0]) { [void]$picked.Add($s) } }
    $shapes = $picked
}

$rows = @()
foreach ($s in $shapes) {
    $name, $size, $density, $night, $font, $rotation, $about = $s
    Log "---- ${name}: $about"
    if ($size) { Shell "wm size $size" } else { Shell 'wm size reset' }
    if ($density) { Shell "wm density $density" } else { Shell 'wm density reset' }
    Shell "cmd uimode night $night"
    Shell "settings put system font_scale $font"
    Shell 'settings put system accelerometer_rotation 0'
    Shell "settings put system user_rotation $rotation"
    Start-Sleep -Seconds 3
    $out = & $flutter test integration_test -d $Device --reporter expanded 2>&1
    $out | Out-File -FilePath $log -Append -Encoding utf8
    $passed = ($out | Select-String -SimpleMatch 'All tests passed!').Count -gt 0
    $fails = $out | Select-String -Pattern '\[E\]$' | ForEach-Object { ($_.Line -replace '^.*?: ', '') -replace ' \[E\]$', '' }
    $result = if ($passed) { 'PASS' } else { 'FAIL' + $(if ($fails) { ': ' + (($fails | Select-Object -Unique) -join '; ') } else { '' }) }
    Log "$name $result"
    $rows += "| ``$name`` | $about | $result |"
}

# Put the device back as it was.
Shell 'wm size reset'; Shell 'wm density reset'; Shell 'cmd uimode night no'
Shell 'settings put system font_scale 1.0'; Shell 'settings put system user_rotation 0'; Shell 'settings put system accelerometer_rotation 1'

$all = ($rows | Where-Object { $_ -match '\| PASS \|$' }).Count
@(
    '# Subul on-device test matrix', '',
    "Device: ``$Device``, Android $release (API $sdk) · $(Get-Date -Format s)", '',
    '| Shape | Stands for | Result |', '|---|---|---|'
) + $rows + @('', "**$all of $($rows.Count) shapes passed.**") | Out-File -FilePath $report -Encoding utf8
Log "DONE: $all of $($rows.Count) shapes passed (device-matrix-report.md)"
if ($all -ne $rows.Count) { exit 1 }
