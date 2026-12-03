@echo off
rem Creates the Google Play upload key once and prints its fingerprints (see tool\make-upload-key.ps1).
cd /d "%~dp0"
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0tool\make-upload-key.ps1"
pause
