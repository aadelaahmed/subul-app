# Creates the Android upload key for Google Play, once.
#   - keystore: %USERPROFILE%\.subul-keys\subul-upload.jks (outside the project, never committed)
#   - android\key.properties: where it is and its password (git-ignored), read by Gradle
#   - upload-key-fingerprints.txt: SHA-1 / SHA-256, needed for the Google sign-in Android client id
# BACK UP the .jks file and key.properties somewhere safe (a password manager or a private drive).
# Losing them is recoverable with Play App Signing (Google can reset the upload key), but slow.
$ErrorActionPreference = 'Stop'
$App = Split-Path -Parent $PSScriptRoot
$dir = Join-Path $env:USERPROFILE '.subul-keys'
$jks = Join-Path $dir 'subul-upload.jks'
$props = Join-Path $App 'android\key.properties'
$out = Join-Path $App 'upload-key-fingerprints.txt'

$jdk = Get-ChildItem (Join-Path $env:USERPROFILE '.jdks') -Directory -ErrorAction SilentlyContinue |
    Where-Object { Test-Path (Join-Path $_.FullName 'bin\keytool.exe') } | Select-Object -First 1
if (-not $jdk) { Write-Host 'No JDK found in %USERPROFILE%\.jdks'; exit 1 }
$keytool = Join-Path $jdk.FullName 'bin\keytool.exe'

if (Test-Path $jks) {
    Write-Host "The upload key already exists: $jks (not replaced)."
} else {
    New-Item -ItemType Directory -Force -Path $dir | Out-Null
    # 32 random letters and digits; PKCS12 keystores use one password for the store and the key.
    $chars = [char[]]'ABCDEFGHJKLMNPQRSTUVWXYZabcdefghijkmnpqrstuvwxyz23456789'
    $bytes = New-Object byte[] 32
    [System.Security.Cryptography.RandomNumberGenerator]::Create().GetBytes($bytes)
    $password = -join ($bytes | ForEach-Object { $chars[$_ % $chars.Length] })
    & $keytool -genkeypair -v -keystore $jks -storetype PKCS12 -alias upload -keyalg RSA -keysize 2048 `
        -validity 10000 -storepass $password -keypass $password -dname 'CN=Subul, O=Subul, C=EG' | Out-Null
    if ($LASTEXITCODE -ne 0) { Write-Host 'keytool failed'; exit 1 }
    @(
        "storePassword=$password",
        "keyPassword=$password",
        'keyAlias=upload',
        ('storeFile=' + ($jks -replace '\\', '/'))
    ) | Set-Content -Path $props -Encoding ascii
    Write-Host "Created $jks and android\key.properties"
}

if (-not (Test-Path $props)) { Write-Host 'android\key.properties is missing; restore it from your backup.'; exit 1 }
$pw = ((Get-Content $props) | Where-Object { $_ -like 'storePassword=*' }) -replace '^storePassword=', ''
$list = & $keytool -list -v -keystore $jks -alias upload -storepass $pw
$sha = $list | Where-Object { $_ -match '^\s*SHA(1|256):' } | ForEach-Object { $_.Trim() }
@(
    'Subul upload key fingerprints (safe to share; they are public parts of the key).',
    'Google Cloud > Credentials > Android OAuth client for package app.subul.subul: use SHA1 below.',
    'After the first upload, also add the SHA-1 Play shows under Setup > App signing (the app signing key).',
    ''
) + $sha | Set-Content -Path $out -Encoding utf8
Get-Content $out
Write-Host ''
Write-Host "BACK UP: $jks and $props"
