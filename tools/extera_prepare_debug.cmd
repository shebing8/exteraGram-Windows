@echo off
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0..\build-windows.ps1" -PrepareOnly %*
exit /b %errorlevel%
