@echo off
rem Installs the Android SDK for release builds and accepts its licences (see tool\android-sdk.ps1).
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\android-sdk.ps1" -AcceptLicenses
pause
