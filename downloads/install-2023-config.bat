@echo off
rem Install 2023 client config into BepInEx/config/
rem Double-click this file. It auto-detects your Rec Room installation.
rem It will request Administrator rights (needed to install BepInEx).

setlocal

set "HERE=%~dp0"
if "%HERE:~-1%"=="\" set "HERE=%HERE:~0,-1%"

if not exist "%HERE%\install-2023-config.ps1" (
    echo Installer script not found: %HERE%\install-2023-config.ps1
    echo Make sure this .bat is next to install-2023-config.ps1 and the .cfg files.
    pause
    exit /b 1
)

powershell -NoProfile -ExecutionPolicy Bypass -File "%HERE%\install-2023-config.ps1"

if errorlevel 1 (
    echo.
    echo Installer exited with an error.
)

pause