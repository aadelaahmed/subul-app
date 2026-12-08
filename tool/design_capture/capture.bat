@echo off
rem Screenshots of every screen, light and dark, for design reviews (see capture.ps1).
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0capture.ps1"
