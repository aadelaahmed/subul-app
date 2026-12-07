# Runs the on-device tests (integration_test/) on a connected Android emulator or phone in several shapes:
# screen size and density, light and dark, normal and the largest text, portrait and landscape.
#   Needs: a booted emulator (or a phone with USB debugging) and the backend in dev mode with the demo data:
#          subul-backend\run-scenarios.bat seed -KeepRunning
#   Usage: tool\device-matrix.ps1 [-Device emulator-5554] [-Only small,tablet]
#   Output: device-matrix.log (everything) and device-matrix-report-api<N>.md (one line per shape, one file per
#           Android version, with what the device really applied: old versions may ignore a setting).
# The device is put back to its own size, density, theme, text size and rotation at the end.
param(
    [string]$Device = '',
    [string[]]$Only = @()
)
$ErrorActionPreference = 'Continue'
$App = Split-Path -Parent $PSScriptRoot
Set-Location $App
$log = Join-Path $App 'device-matrix.log'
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
# The value a command prints on its last line ("Override size: 720x1280" -> "720x1280").
function Value([string]$cmd) {
    $o = @(& $adb -s $Device shell $cmd 2>&1 | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
    if ($o.Count -gt 0) { $o[-1] -replace '^[^:]*:\s*', '' } else { '?' }
}
# Dark or light for the whole phone. Android 9 and older have no "cmd uimode": call the service itself
# (IUiModeManager: 4 = setNightMode, 5 = getNightMode; 1 = no, 2 = yes). The app's own report checks the result.
function Set-Night([string]$night) {
    if ("$(& $adb -s $Device shell "cmd uimode night $night" 2>&1)" -notmatch 'Night mode') {
        Shell "service call uimode 4 i32 $(if ($night -eq 'yes') { 2 } else { 1 })"
    }
}
function Get-Night {
    $o = "$(& $adb -s $Device shell 'cmd uimode night' 2>&1)"
    if ($o -match 'Night mode:\s*(\w+)') { return $Matches[1] }
    switch -regex ("$(& $adb -s $Device shell 'service call uimode 5' 2>&1)") { '0000000?2 ' { 'yes' } '0000000?1 ' { 'no' } default { '?' } }
}
$release = (& $adb -s $Device shell getprop ro.build.version.release).Trim()
$sdk = (& $adb -s $Device shell getprop ro.build.version.sdk).Trim()
$model = (& $adb -s $Device shell getprop ro.product.model).Trim()
$report = Join-Path $App "device-matrix-report-api$sdk.md"
Log "device $Device ($model), Android $release (API $sdk)"

# Android 10 and older refuse to change dark mode from the plain adb shell (it needs MODIFY_DAY_NIGHT_MODE).
# Emulator images other than the "Google Play" ones let adb run as root, which may. Phones keep the plain shell.
$rooted = $false
if ((& $adb -s $Device shell getprop ro.build.type).Trim() -ne 'user' -and (& $adb -s $Device shell id -u).Trim() -ne '0') {
    & $adb -s $Device root *>> $log
    Start-Sleep -Seconds 3
    & $adb -s $Device wait-for-device
    # adbd restarts on "adb root"; a command sent before it answers again can hang for good.
    for ($i = 0; $i -lt 30 -and "$(& $adb -s $Device shell echo ready 2>$null)".Trim() -ne 'ready'; $i++) { Start-Sleep -Seconds 1 }
    Start-Sleep -Seconds 2
    $rooted = (& $adb -s $Device shell id -u).Trim() -eq '0'
    Log "adb runs as root: $rooted (so dark mode can be set on old Android versions)"
}

# The backend must answer at 10.0.2.2:8080 from the emulator (127.0.0.1:8080 on this computer).
try { Invoke-WebRequest -UseBasicParsing -TimeoutSec 5 'http://127.0.0.1:8080/actuator/health' | Out-Null }
catch { Log 'FAILED: no backend on 127.0.0.1:8080: run subul-backend\run-scenarios.bat seed -KeepRunning'; exit 1 }

# Install once and allow notifications, so Android 13+ does not cover the app with its permission dialog.
Log 'building and installing the debug app'
& $flutter build apk --debug *>> $log
# A time limit and one retry: an install that meets a restarting adbd never returns.
$installed = $false
for ($try = 1; $try -le 2 -and -not $installed; $try++) {
    $p = Start-Process -FilePath $adb -ArgumentList "-s $Device install -r build\app\outputs\flutter-apk\app-debug.apk" `
        -NoNewWindow -PassThru
    $null = $p.Handle  # without this, PowerShell 5.1 may report no exit code
    if (-not $p.WaitForExit(300000)) { $p.Kill(); Log "install did not finish in 5 minutes (try $try)"; continue }
    $installed = $p.ExitCode -eq 0
}
if (-not $installed) { Log 'FAILED: could not install the debug app'; exit 1 }
if ([int]$sdk -ge 33) { Shell 'pm grant app.subul.subul android.permission.POST_NOTIFICATIONS' }

# name, size (px), density (dpi), night (yes/no), font scale, rotation (0 portrait, 1 landscape), what it stands for
$shapes = @(
    @('phone', '', '', 'no', '1.0', '0', 'the emulator as it is'),
    @('small', '720x1280', '320', 'yes', '1.3', '0', '360x640 dp, dark, larger text (a common budget phone)'),
    @('smallest', '480x854', '240', 'no', '2.0', '0', '320x569 dp, largest text (old small phones, iPhone SE size)'),
    @('tablet', '1600x2560', '320', 'yes', '1.0', '0', '800x1280 dp, dark (a 10" tablet)'),
    @('landscape', '', '', 'no', '1.3', '1', 'the phone turned sideways, larger text')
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
    Set-Night $night
    Shell "settings put system font_scale $font"
    # A size change makes Android rewrite the rotation a moment later: rotate only once the display has settled.
    Start-Sleep -Seconds 3
    Shell 'settings put system accelerometer_rotation 0'
    Shell "settings put system user_rotation $rotation"
    Start-Sleep -Seconds 2
    Log ("device settings: $(Value 'wm size'), $(Value 'wm density') dpi, night $(Get-Night), " +
        "text $(Value 'settings get system font_scale'), rotation $(Value 'settings get system user_rotation')")

    $out = & $flutter test integration_test -d $Device --reporter expanded 2>&1
    $out | Out-File -FilePath $log -Append -Encoding utf8
    $passed = ($out | Select-String -SimpleMatch 'All tests passed!').Count -gt 0
    $fails = $out | Select-String -Pattern '\[E\]$' | ForEach-Object { ($_.Line -replace '^.*?: ', '') -replace ' \[E\]$', '' }

    # Check the shape the app itself got (app_test.dart prints it): an old Android may ignore a setting silently,
    # and a pass in the wrong shape proves nothing about that shape.
    $line = $out | Select-String -Pattern 'SUBUL-SHAPE: (.+)$' | Select-Object -First 1
    $saw = if ($line) { $line.Matches[0].Groups[1].Value.Trim() } else { '?' }
    $missed = @()
    $theme = if ($night -eq 'yes') { 'dark' } else { 'light' }
    if ($saw -notmatch "\b$theme\b") { $missed += "not $theme" }
    if ($saw -notmatch "text $([regex]::Escape($font))\b") { $missed += "text not $font" }
    if ($saw -match '^(\d+)x(\d+) dp') {
        $w = [int]$Matches[1]; $h = [int]$Matches[2]
        if (($w -gt $h) -ne ($rotation -eq '1')) { $missed += $(if ($rotation -eq '1') { 'not landscape' } else { 'not portrait' }) }
        if ($size -and $density) {
            $want = [math]::Round([int]($size -split 'x')[0] * 160 / [int]$density)
            if ([math]::Abs($w - $want) -gt 2) { $missed += "width $w dp, not $want" }
        }
    } else { $missed += 'the app did not report its shape' }

    $result = if ($passed) { 'PASS' } else { 'FAIL' + $(if ($fails) { ': ' + (($fails | Select-Object -Unique) -join '; ') } else { '' }) }
    if ($missed.Count -gt 0) { $result = "WRONG SHAPE ($($missed -join ', ')); tests: $result" }
    Log "$name $result"
    $rows += "| ``$name`` | $about | $saw | $result |"
}

# Put the device back as it was.
Shell 'wm size reset'; Shell 'wm density reset'; Set-Night 'no'
Shell 'settings put system font_scale 1.0'; Shell 'settings put system user_rotation 0'; Shell 'settings put system accelerometer_rotation 1'
if ($rooted) { & $adb -s $Device unroot *>> $log }

$all = ($rows | Where-Object { $_ -match '\| PASS \|$' }).Count
@(
    '# Subul on-device test matrix', '',
    "Device: ``$Device`` ($model), Android $release (API $sdk) · $(Get-Date -Format s)", '',
    '| Shape | Stands for | What the app got | Result |', '|---|---|---|---|'
) + $rows + @('', "**$all of $($rows.Count) shapes passed.**") | Out-File -FilePath $report -Encoding utf8
Log "DONE: $all of $($rows.Count) shapes passed ($(Split-Path -Leaf $report))"
if ($all -ne $rows.Count) { exit 1 }
