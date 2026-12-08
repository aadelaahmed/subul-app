# Installs Flutter (stable, official zip) into %USERPROFILE%\.subul-tools\flutter if missing, then checks the app:
# flutter create (platform folders, existing files kept) -> pub get -> analyze -> test.
# Logs: flutter-check.log (steps), flutter-analyze.log, flutter-test.log - all in the app folder.
param([string]$App = (Split-Path -Parent $PSScriptRoot))

$ErrorActionPreference = 'Continue'
$tools = Join-Path $env:USERPROFILE '.subul-tools'
$sdkRoot = Join-Path $tools 'sdk'
$flutterHome = Join-Path $sdkRoot 'flutter'
$log = Join-Path $App 'flutter-check.log'
function Log($m) { "=== $(Get-Date -Format 'HH:mm:ss') $m" | Out-File -FilePath $log -Append -Encoding utf8 }

"=== started $(Get-Date)" | Out-File -FilePath $log -Encoding utf8
New-Item -ItemType Directory -Force -Path $tools | Out-Null

# Git is required by the Flutter tool.
$gitDirs = @('C:\Program Files\Git\cmd', 'C:\Program Files\Git\bin')
foreach ($d in $gitDirs) { if (Test-Path $d) { $env:PATH = "$d;$env:PATH" } }
$git = Get-Command git -ErrorAction SilentlyContinue
if (-not $git) { Log 'FAILED: git not found'; exit 1 }
Log "git: $($git.Source)"

# Stop an earlier, stalled 'git clone' of Flutter from a previous version of this script.
Get-CimInstance Win32_Process -ErrorAction SilentlyContinue |
    Where-Object { ($_.Name -eq 'git.exe' -and $_.CommandLine -like '*subul-tools*') -or
                   ($_.Name -eq 'git-remote-https.exe' -and $_.CommandLine -like '*flutter/flutter*') } |
    ForEach-Object { Stop-Process -Id $_.ProcessId -Force -ErrorAction SilentlyContinue }

if (-not (Test-Path (Join-Path $flutterHome 'bin\flutter.bat'))) {
    # Official SDK zip from Google storage (faster and resumable here than a GitHub clone).
    $releases = Invoke-RestMethod 'https://storage.googleapis.com/flutter_infra_release/releases/releases_windows.json'
    $stableHash = $releases.current_release.stable
    $release = $releases.releases | Where-Object { $_.hash -eq $stableHash } | Select-Object -First 1
    $url = "$($releases.base_url)/$($release.archive)"
    $zip = Join-Path $tools 'flutter.zip'
    Log "downloading Flutter $($release.version) from $url"
    $curl = Join-Path $env:SystemRoot 'System32\curl.exe'
    for ($try = 1; $try -le 30; $try++) {
        # -C - resumes a partial file; give up on a stalled connection after 60 s below 1 KB/s and retry.
        & $curl -L -C - --retry 5 --speed-limit 1024 --speed-time 60 -sS -o $zip $url 2>> $log
        if ($LASTEXITCODE -eq 0) { break }
        Log "download attempt $try ended with $LASTEXITCODE, resuming"
        Start-Sleep -Seconds 5
    }
    if ($LASTEXITCODE -ne 0) { Log 'FAILED: could not download Flutter'; exit 1 }
    Log "downloaded $((Get-Item $zip).Length) bytes; extracting"
    if (Test-Path $flutterHome) { Remove-Item -Recurse -Force $flutterHome }
    New-Item -ItemType Directory -Force -Path $sdkRoot | Out-Null
    & tar -xf $zip -C $sdkRoot 2>> $log
    if (-not (Test-Path (Join-Path $flutterHome 'bin\flutter.bat'))) { Log 'FAILED: extract'; exit 1 }
    Remove-Item $zip
    Log 'Flutter extracted'
}
$env:PATH = "$(Join-Path $flutterHome 'bin');$env:PATH"
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:CI = 'true'   # no interactive prompts

Log 'flutter --version (first run downloads the Dart SDK)'
& flutter --version *>> $log
& flutter config --no-analytics *>> $log

Set-Location $App

# The design's fonts (SIL Open Font License), downloaded once into assets/fonts.
$fontDir = Join-Path $App 'assets\fonts'
$fonts = @(
    # Design 9 Siraj (doc 33): Noto Kufi Arabic for titles and names, Tajawal for everything else.
    @{ Family = 'Noto Kufi Arabic'; Weights = @{ 500 = 'NotoKufiArabic-Medium.ttf'; 600 = 'NotoKufiArabic-SemiBold.ttf'; 700 = 'NotoKufiArabic-Bold.ttf'; 800 = 'NotoKufiArabic-ExtraBold.ttf' } },
    @{ Family = 'Tajawal'; Weights = @{ 400 = 'Tajawal-Regular.ttf'; 500 = 'Tajawal-Medium.ttf'; 700 = 'Tajawal-Bold.ttf'; 800 = 'Tajawal-ExtraBold.ttf' } }
)
New-Item -ItemType Directory -Force -Path $fontDir | Out-Null
$curl = Join-Path $env:SystemRoot 'System32\curl.exe'
foreach ($font in $fonts) {
    foreach ($weight in $font.Weights.Keys) {
        $target = Join-Path $fontDir $font.Weights[$weight]
        if (Test-Path $target) { continue }
        # Without a browser user agent, the Google Fonts CSS API answers with plain .ttf links.
        $family = $font.Family -replace ' ', '+'
        $css = (& $curl -sS -A 'curl/8' "https://fonts.googleapis.com/css2?family=${family}:wght@$weight") -join "`n"
        $match = [regex]::Match($css, 'url\((https://[^)]+\.ttf)\)')
        if (-not $match.Success) { Log "FAILED: no .ttf link for $($font.Family) $weight"; exit 1 }
        & $curl -sS -L -o $target $match.Groups[1].Value
        if ($LASTEXITCODE -ne 0) { Log "FAILED: download of $target"; exit 1 }
        Log "font $($font.Weights[$weight]) downloaded"
    }
}
# Files replaced by the scenario kit (lib/dev/scenarios, tool/scenarios.dart) in Dec 2026.
foreach ($old in @('lib\dev\smoke_check.dart', 'lib\dev\api_playground.dart', 'tool\smoke.dart',
                   '..\subul-backend\live-check.bat', '..\subul-backend\scripts\live-check.ps1')) {
    $p = Join-Path $App $old
    if (Test-Path $p) { Remove-Item $p -Force; Log "removed replaced file $old" }
}

Log 'flutter create (adds android/ios/web, keeps existing files)'
& flutter create . --org app.subul --project-name subul --platforms android,ios,web *>> $log
Log 'flutter pub get'
& flutter pub get *>> $log
Log "pub get exit $LASTEXITCODE"
Log 'flutter analyze'
& flutter analyze *> (Join-Path $App 'flutter-analyze.log')
Log "analyze exit $LASTEXITCODE"
Log 'flutter test'
& flutter test --reporter expanded *> (Join-Path $App 'flutter-test.log')
Log "test exit $LASTEXITCODE"
Log 'DONE'
