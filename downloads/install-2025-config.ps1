<#
.SYNOPSIS
  Install the Rec Room 2025 client + 2025 patch for recroomed on Windows.
  Downloads the client (~6-8 GB) and patch if not already present.
#>
$ErrorActionPreference = 'Continue'

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$ClientDir = Join-Path $env:USERPROFILE 'recroom-2025'
$Mirror = 'https://s3.g.megas4.com/2koayuyiwxv4groxzwdbbxg43cwustavrkvfb/recflare/2025/client.zip'
$PatchUrl = 'https://github.com/recflare/patch-2025/releases/download/v0.0.8/2025Patch-v0.0.8-x64.zip'

if (-not (Test-Path $ClientDir)) { New-Item -ItemType Directory -Force -Path $ClientDir | Out-Null }
Set-Location $ClientDir

if (-not (Test-Path (Join-Path $ClientDir 'Recroom_Release.exe'))) {
    Write-Host "Downloading Rec Room 2025 client (~6-8 GB)..." -ForegroundColor Cyan
    Invoke-WebRequest -Uri $Mirror -OutFile (Join-Path $ClientDir 'client.zip') -UseBasicParsing
    Write-Host "Extracting..." -ForegroundColor Cyan
    Expand-Archive -Path (Join-Path $ClientDir 'client.zip') -DestinationPath $ClientDir -Force
    Remove-Item (Join-Path $ClientDir 'client.zip') -ErrorAction SilentlyContinue
}

'480' | Set-Content -Path (Join-Path $ClientDir 'steam_appid.txt') -NoNewline

if (-not (Test-Path (Join-Path $ClientDir '2025Patch.dll'))) {
    Write-Host "Downloading 2025 patch..." -ForegroundColor Cyan
    Invoke-WebRequest -Uri $PatchUrl -OutFile (Join-Path $ClientDir '2025Patch.zip') -UseBasicParsing
    Expand-Archive -Path (Join-Path $ClientDir '2025Patch.zip') -DestinationPath $ClientDir -Force
    Remove-Item (Join-Path $ClientDir '2025Patch.zip') -ErrorAction SilentlyContinue
}

$ini = Join-Path $ClientDir '2025patch.ini'
if (Test-Path $ini) {
    $c = Get-Content -Raw -Path $ini
    $c = $c -replace '(?m)^ApiHost=.*', 'ApiHost=ns.rec.localhost'
    $c = $c -replace '(?m)^PhotonHost=.*', 'PhotonHost=127.0.0.1'
    $c = $c -replace '(?m)^PhotonPort=.*', 'PhotonPort=5058'
    Set-Content -Path $ini -Value $c -NoNewline
} else {
    @"
[config]
ApiHost=ns.rec.localhost
PhotonHost=127.0.0.1
PhotonPort=5058
EnableConsole=false
BlockDeadHosts=true
SuppressDuidMismatch=true
EnableTracing=false
"@ | Set-Content -Path $ini
}

Write-Host ""
Write-Host "2025 client setup complete in: $ClientDir" -ForegroundColor Green
Write-Host "Launch with RecRoomScreen.bat (via wine) or Recroom_Release.exe"
Write-Host "Backend: ns.rec.localhost:8443  Photon: 127.0.0.1:5058"
Read-Host "Press Enter to exit"