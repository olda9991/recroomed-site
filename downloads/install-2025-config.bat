@echo off
rem Install Rec Room 2025 client + 2025 patch for recroomed
rem Double-click this file. Downloads client (~6-8 GB) if missing.

setlocal
set "HERE=%~dp0"
if "%HERE:~-1%"=="\" set "HERE=%HERE:~0,-1%"

if not exist "%HERE%\install-2025-config.ps1" (
    echo Installer script not found: %HERE%\install-2025-config.ps1
    pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%\install-2025-config.ps1"

if errorlevel 1 (
    echo.
    echo Installer exited with an error.
)
pause