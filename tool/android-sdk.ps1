# Installs the Android SDK for release builds into %USERPROFILE%\.subul-tools\android-sdk, accepts the SDK
# licences (only with -AcceptLicenses), installs platform-tools and the NDK Flutter asks for, and points
# Flutter at it. Gradle downloads the exact platform and build-tools on the first build.
#
# Why a pinned, older command-line tools release: from late 2026 Google's newest command-line tools turn
# `sdkmanager` into a wrapper around the new Android CLI (`android sdk ...`), which no longer understands
# package names like `ndk;28.2.13676358`. Flutter's Gradle build still calls sdkmanager with those names,
# so the SDK keeps the last classic sdkmanager as cmdline-tools\latest. The new CLI, if it was installed
# earlier, is kept in cmdline-tools\android-cli.
param([switch]$AcceptLicenses)
$ErrorActionPreference = 'Continue'
$App = Split-Path -Parent $PSScriptRoot
$log = Join-Path $App 'android-sdk.log'
function Log($m) { $line = "=== $(Get-Date -Format 'HH:mm:ss') $m"; $line | Out-File -FilePath $log -Append -Encoding utf8; Write-Host $line }
"=== started $(Get-Date)" | Out-File -FilePath $log -Encoding utf8

$sdk = Join-Path $env:USERPROFILE '.subul-tools\android-sdk'
$latest = Join-Path $sdk 'cmdline-tools\latest'
$sdkmanager = Join-Path $latest 'bin\sdkmanager.bat'
$flutterRoot = Join-Path $env:USERPROFILE '.subul-tools\sdk\flutter'
$jdk = Get-ChildItem (Join-Path $env:USERPROFILE '.jdks') -Directory -ErrorAction SilentlyContinue |
    Where-Object { $_.Name -match '(^|-)(17|21)\.' -and (Test-Path (Join-Path $_.FullName 'bin\java.exe')) } | Select-Object -First 1
if (-not $jdk) { Log 'FAILED: no JDK 17/21 in %USERPROFILE%\.jdks'; exit 1 }
$env:JAVA_HOME = $jdk.FullName
$env:PATH = "$(Join-Path $jdk.FullName 'bin');$env:PATH"
$env:ANDROID_HOME = $sdk

# 1. Classic command-line tools as cmdline-tools\latest.
if (Test-Path (Join-Path $latest 'bin\android.exe')) {
    $cli = Join-Path $sdk 'cmdline-tools\android-cli'
    if (Test-Path $cli) { Remove-Item $cli -Recurse -Force }
    Move-Item $latest $cli
    Log 'moved the new Android CLI tools aside to cmdline-tools\android-cli'
}
if (-not (Test-Path $sdkmanager)) {
    $installed = $false
    foreach ($zipName in @('commandlinetools-win-13114758_latest.zip', 'commandlinetools-win-11076708_latest.zip')) {
        $zip = Join-Path $env:TEMP $zipName
        Log "downloading $zipName"
        & curl.exe -sSfL -C - --retry 5 -o $zip "https://dl.google.com/android/repository/$zipName"
        if ($LASTEXITCODE -ne 0) { Log "not available: $zipName"; continue }
        $tmp = Join-Path $sdk 'cmdline-tools\_unzip'
        if (Test-Path $tmp) { Remove-Item $tmp -Recurse -Force }
        New-Item -ItemType Directory -Force -Path $tmp | Out-Null
        & tar.exe -xf $zip -C $tmp
        Move-Item (Join-Path $tmp 'cmdline-tools') $latest
        Remove-Item $tmp -Recurse -Force
        $installed = $true
        break
    }
    if (-not $installed) { Log 'FAILED: could not download the command-line tools'; exit 1 }
    Log 'classic command-line tools installed'
}

if (-not $AcceptLicenses) {
    Log 'STOPPED: run with -AcceptLicenses to accept the Android SDK licences and finish (android-sdk.bat does)'
    exit 2
}

# 2. Licences, platform-tools and the NDK version this Flutter release builds with.
$yes = ('y' + [Environment]::NewLine) * 40
function SdkManager([string[]]$arguments) {
    "--- sdkmanager $($arguments -join ' ')" | Out-File -FilePath $log -Append -Encoding utf8
    $yes | & $sdkmanager "--sdk_root=$sdk" @arguments 2>&1 | ForEach-Object { "$_" } |
        Where-Object { $_ -notmatch '^\[=*\s*\]|^\s*$' } | Out-File -FilePath $log -Append -Encoding utf8
}
Log 'accepting the Android SDK licences'
SdkManager @('--licenses')
$ndk = $null
$ext = Get-ChildItem (Join-Path $flutterRoot 'packages\flutter_tools\gradle') -Recurse -Include 'FlutterExtension.kt', '*.groovy' -ErrorAction SilentlyContinue |
    Select-String -Pattern 'ndkVersion[^"]*"([0-9.]+)"' | Select-Object -First 1
if ($ext) { $ndk = $ext.Matches[0].Groups[1].Value }
$packages = @('platform-tools')
if ($ndk) { $packages += "ndk;$ndk"; Log "Flutter builds with NDK $ndk" } else { Log 'NDK version not found in Flutter: Gradle will ask for it' }
Log "installing $($packages -join ', ') (the NDK is about 1 GB)"
SdkManager $packages
if (-not (Test-Path (Join-Path $sdk 'platform-tools'))) { Log 'FAILED: platform-tools not installed (see android-sdk.log)'; exit 1 }
if ($ndk -and -not (Test-Path (Join-Path $sdk "ndk\$ndk"))) { Log "FAILED: NDK $ndk not installed (see android-sdk.log)"; exit 1 }

$flutter = Join-Path $flutterRoot 'bin\flutter.bat'
& $flutter config --android-sdk $sdk 2>&1 | Out-File -FilePath $log -Append -Encoding utf8
Log "DONE: Android SDK at $sdk"
