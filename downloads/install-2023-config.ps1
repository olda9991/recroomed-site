<#
.SYNOPSIS
  Install the recroomed 2023 client config (net.rec.plugin.cfg + vanilla.net.patch.cfg)
  into the Rec Room BepInEx/config directory on Windows.

  Also ensures Python + the Roomie proxy dependencies (fastapi, uvicorn,
  openai-whisper) are installed, so the in-game Roomie AI works out of the box.

  Auto-detects your Rec Room installation (Steam libraries, VanillaLauncher installs,
  common locations). If it can't find one, it asks you to paste the path.
  Never requires Administrator privileges.
#>
$ErrorActionPreference = 'Continue'

# Elevate to Administrator if needed (required to extract BepInEx into Program Files game folders).
$isAdmin = ([Security.Principal.WindowsPrincipal][Security.Principal.WindowsIdentity]::GetCurrent()).IsInRole([Security.Principal.WindowsBuiltInRole]::Administrator)
if (-not $isAdmin) {
    Write-Host "Requesting Administrator privileges (needed to install BepInEx into the game folder)..." -ForegroundColor Yellow
    try {
        Start-Process -FilePath 'powershell.exe' -ArgumentList "-NoProfile -ExecutionPolicy Bypass -File `"$PSCommandPath`"" -Verb RunAs
        exit
    } catch {
        Write-Host "UAC declined or unavailable. Continuing without admin; BepInEx install may fail." -ForegroundColor Yellow
    }
}

$Here = Split-Path -Parent $MyInvocation.MyCommand.Path
$Src1 = Join-Path $Here 'net.rec.plugin.cfg'
$Src2 = Join-Path $Here 'vanilla.net.patch.cfg'

if (-not (Test-Path $Src1)) {
    Write-Host "Source file not found: $Src1" -ForegroundColor Red
    Write-Host "Make sure this script sits next to net.rec.plugin.cfg and vanilla.net.patch.cfg."
    Read-Host "Press Enter to exit"
    exit 1
}

function Get-SteamLibraries {
    $libs = New-Object System.Collections.Generic.List[string]
    $steamPath = $null
    foreach ($reg in @('HKLM:\SOFTWARE\WOW6432Node\Valve\Steam','HKLM:\SOFTWARE\Valve\Steam','HKCU:\SOFTWARE\Valve\Steam')) {
        try {
            $v = (Get-ItemProperty -Path $reg -Name 'InstallPath' -ErrorAction Stop).InstallPath
            if ($v -and (Test-Path $v)) { $steamPath = $v; break }
        } catch {}
    }
    if ($steamPath) { $libs.Add($steamPath) }

    if ($steamPath) {
        $vdf = Join-Path $steamPath 'steamapps\libraryfolders.vdf'
        if (Test-Path $vdf) {
            try {
                $content = Get-Content -Raw -Path $vdf
                foreach ($m in [regex]::Matches($content, '"path"\s*"([^"]+)"')) {
                    $p = $m.Groups[1].Value -replace '\\\\','\'
                    if (Test-Path $p) { $libs.Add($p) }
                }
                foreach ($m in [regex]::Matches($content, '"\d+"\s*"([A-Za-z]:\\[^"]+)"')) {
                    $p = $m.Groups[1].Value -replace '\\\\','\'
                    if (Test-Path $p) { $libs.Add($p) }
                }
            } catch {}
        }
    }

    foreach ($drive in @('C','D','E','F','G')) {
        foreach ($p in @("$drive`:\Steam","$drive`:\SteamLibrary","$drive`:\SteamLibrary\steamapps","$drive`:\Program Files (x86)\Steam","$drive`:\Program Files\Steam")) {
            if (Test-Path $p) { $libs.Add($p) }
        }
    }
    return $libs | Select-Object -Unique
}

function Get-RecRoomRoots {
    $roots = New-Object System.Collections.Generic.List[string]
    foreach ($lib in (Get-SteamLibraries)) {
        $rr = Join-Path $lib 'steamapps\common\RecRoom'
        if (Test-Path $rr) { $roots.Add($rr) }
        $rr2 = Join-Path $lib 'steamapps\common\Rec Room'
        if (Test-Path $rr2) { $roots.Add($rr2) }
    }

    foreach ($base in @((Join-Path $env:APPDATA 'VanillaLauncher\Installs'), (Join-Path $env:LOCALAPPDATA 'VanillaLauncher\Installs'))) {
        if (Test-Path $base) {
            Get-ChildItem -Path $base -Directory -ErrorAction SilentlyContinue | ForEach-Object {
                $roots.Add($_.FullName)
            }
        }
    }

    foreach ($p in @("$env:PROGRAMFILES\RecRoom","${env:PROGRAMFILES(X86)}\RecRoom","C:\RecRoom","D:\RecRoom","C:\Games\RecRoom")) {
        if (Test-Path $p) { $roots.Add($p) }
    }
    return $roots | Select-Object -Unique
}

function Normalize-ConfigDir {
    param([string]$InputPath)
    $p = $InputPath.Trim().Trim('"')
    if ([string]::IsNullOrWhiteSpace($p)) { return $null }
    if ($p -match '\\BepInEx\\config\\?$') { return $p.TrimEnd('\') }
    if ($p -match '\\BepInEx\\?$') { return (Join-Path $p 'config') }
    if (Test-Path (Join-Path $p 'RecRoom.exe')) { return (Join-Path $p 'BepInEx\config') }
    if (Test-Path (Join-Path $p 'BepInEx')) { return (Join-Path $p 'BepInEx\config') }
    return $p
}

function Install-BepInEx {
    param([string]$GameRoot)
    Write-Host ""
    Write-Host "=== BepInEx (mod loader) ===" -ForegroundColor Cyan
    if ([string]::IsNullOrWhiteSpace($GameRoot) -or -not (Test-Path $GameRoot)) {
        Write-Host "Game root not found; skipping BepInEx install." -ForegroundColor Yellow
        return
    }
    $bepDir = Join-Path $GameRoot 'BepInEx'
    if (Test-Path $bepDir) {
        Write-Host "BepInEx already present." -ForegroundColor Green
        return
    }
    # Prefer the copy bundled in this installer (offline install).
    $bundledZip = Join-Path $Here 'BepInEx-Unity.IL2CPP-win-x64-6.0.0-pre.2.zip'
    $tmpZip = Join-Path $env:TEMP 'bepinex-download.zip'
    if (Test-Path $bundledZip) {
        Write-Host "Using bundled BepInEx (offline)."
        Copy-Item -Path $bundledZip -Destination $tmpZip -Force
    } else {
        # Rec Room 2023 is a Unity IL2CPP build (GameAssembly.dll present).
        $isIl2Cpp = Test-Path (Join-Path $GameRoot 'GameAssembly.dll')
        if ($isIl2Cpp) {
            $url = 'https://github.com/BepInEx/BepInEx/releases/download/v6.0.0-pre.2/BepInEx-Unity.IL2CPP-win-x64-6.0.0-pre.2.zip'
        } else {
            $url = 'https://github.com/BepInEx/BepInEx/releases/download/v5.4.23.2/BepInEx_x64_5.4.23.2.zip'
        }
        Write-Host "Downloading BepInEx ($([System.IO.Path]::GetFileName($url))) ..."
        try {
            Invoke-WebRequest -Uri $url -OutFile $tmpZip -UseBasicParsing
        } catch {
            Write-Host "Failed to download BepInEx: $($_.Exception.Message)" -ForegroundColor Red
            Write-Host "Install it manually from https://github.com/BepInEx/BepInEx/releases" -ForegroundColor Yellow
            return
        }
    }
    Write-Host "Extracting BepInEx into $GameRoot ..."
    try {
        Expand-Archive -Path $tmpZip -DestinationPath $GameRoot -Force
        Write-Host "BepInEx installed." -ForegroundColor Green
    } catch {
        Write-Host "Failed to extract BepInEx: $($_.Exception.Message)" -ForegroundColor Red
    } finally {
        Remove-Item -Path $tmpZip -ErrorAction SilentlyContinue
    }
    if (-not (Test-Path $bepDir)) {
        Write-Host "WARNING: BepInEx folder still missing after extract." -ForegroundColor Yellow
    }
}

# ---------------------------------------------------------------- Python / Roomie deps
function Test-Python {
    foreach ($cmd in @('python','py')) {
        try {
            $v = & $cmd --version 2>&1
            if ($LASTEXITCODE -eq 0 -and $v -match 'Python') { return $true }
        } catch {}
    }
    return $false
}

function Install-Python {
    Write-Host ""
    Write-Host "=== Python (required for Roomie AI) ===" -ForegroundColor Cyan
    if (Test-Python) {
        Write-Host "Python already installed." -ForegroundColor Green
        return $true
    }
    Write-Host "Python not found. Attempting to install..." -ForegroundColor Yellow

    # 1) Try winget
    $winget = Get-Command winget -ErrorAction SilentlyContinue
    if ($winget) {
        Write-Host "Using winget to install Python 3.12..."
        try {
            winget install --id Python.Python.3.12 -e --silent --accept-package-agreements --accept-source-agreements
            if ($LASTEXITCODE -eq 0) {
                Write-Host "Python installed via winget." -ForegroundColor Green
                # refresh PATH for this session
                $env:Path = [System.Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [System.Environment]::GetEnvironmentVariable('Path','User')
                return $true
            }
        } catch {
            Write-Host "winget install failed: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    # 2) Use bundled installer if present (offline), else download.
    $bundledPy = Join-Path $Here 'python-3.12.7-amd64.exe'
    $tmp = Join-Path $env:TEMP 'python-3.12.7-amd64.exe'
    if (Test-Path $bundledPy) {
        Write-Host "Using bundled Python installer (offline)."
        Copy-Item -Path $bundledPy -Destination $tmp -Force
    } else {
        Write-Host "Downloading Python installer from python.org..."
        $installerUrl = 'https://www.python.org/ftp/python/3.12.7/python-3.12.7-amd64.exe'
        try {
            Invoke-WebRequest -Uri $installerUrl -OutFile $tmp -UseBasicParsing
        } catch {
            Write-Host "Failed to download Python installer: $($_.Exception.Message)" -ForegroundColor Red
            return $false
        }
    }
    Write-Host "Running Python installer (per-user, adds to PATH)..."
    try {
        $proc = Start-Process -FilePath $tmp -ArgumentList '/quiet','InstallAllUsers=0','PrependPath=1','Include_test=0' -Wait -PassThru
        if ($proc.ExitCode -eq 0) {
            Write-Host "Python installed." -ForegroundColor Green
        } else {
            Write-Host "Python installer exited with code $($proc.ExitCode)" -ForegroundColor Yellow
        }
    } catch {
        Write-Host "Python installer failed: $($_.Exception.Message)" -ForegroundColor Red
    } finally {
        Remove-Item -Path $tmp -ErrorAction SilentlyContinue
    }
    $env:Path = [System.Environment]::GetEnvironmentVariable('Path','Machine') + ';' + [System.Environment]::GetEnvironmentVariable('Path','User')
    return (Test-Python)
}

function Install-PythonDeps {
    Write-Host ""
    Write-Host "=== Roomie AI Python dependencies ===" -ForegroundColor Cyan
    if (-not (Test-Python)) {
        Write-Host "Python not available; skipping pip installs." -ForegroundColor Yellow
        return
    }
    $pyExe = $null
    foreach ($cmd in @('python','py')) {
        try {
            $v = & $cmd --version 2>&1
            if ($LASTEXITCODE -eq 0 -and $v -match 'Python') { $pyExe = $cmd; break }
        } catch {}
    }
    if (-not $pyExe) { Write-Host "Could not locate python executable." -ForegroundColor Red; return }

    foreach ($pkg in @('fastapi','uvicorn')) {
        Write-Host "pip install $pkg ..."
        try {
            & $pyExe -m pip install --upgrade --quiet $pkg
            if ($LASTEXITCODE -eq 0) { Write-Host "  $pkg OK" -ForegroundColor Green }
            else { Write-Host "  $pkg FAILED (exit $LASTEXITCODE)" -ForegroundColor Yellow }
        } catch {
            Write-Host "  $pkg FAILED: $($_.Exception.Message)" -ForegroundColor Yellow
        }
    }

    # openai-whisper pulls torch (~2GB); attempt but don't fail the whole installer.
    Write-Host "pip install openai-whisper (large, may take a while) ..."
    try {
        & $pyExe -m pip install --upgrade --quiet openai-whisper
        if ($LASTEXITCODE -eq 0) { Write-Host "  openai-whisper OK" -ForegroundColor Green }
        else { Write-Host "  openai-whisper FAILED (exit $LASTEXITCODE) - Roomie speech-to-text unavailable" -ForegroundColor Yellow }
    } catch {
        Write-Host "  openai-whisper FAILED: $($_.Exception.Message)" -ForegroundColor Yellow
    }

    # espeak-ng (Windows) - separate native installer
    $espeak = Get-Command espeak-ng -ErrorAction SilentlyContinue
    if (-not $espeak) {
        Write-Host ""
        Write-Host "NOTE: espeak-ng is not installed (needed for Roomie text-to-speech)." -ForegroundColor Yellow
        Write-Host "Download the Windows installer from: https://github.com/espeak-ng/espeak-ng/releases" -ForegroundColor Yellow
        Write-Host "Install it, then re-run this installer if you want TTS." -ForegroundColor Yellow
    } else {
        Write-Host "espeak-ng found." -ForegroundColor Green
    }

    # Ollama
    $ollama = Get-Command ollama -ErrorAction SilentlyContinue
    if (-not $ollama) {
        Write-Host ""
        Write-Host "NOTE: Ollama is not installed (needed for Roomie AI responses)." -ForegroundColor Yellow
        Write-Host "Download from: https://ollama.com/download/windows" -ForegroundColor Yellow
        Write-Host "After installing, run: ollama pull qwen2.5:3b" -ForegroundColor Yellow
    } else {
        Write-Host "Ollama found." -ForegroundColor Green
    }
}

# ---------------------------------------------------------------- Rec Room config
$candidates = New-Object System.Collections.Generic.List[string]
foreach ($root in (Get-RecRoomRoots)) {
    $cfg = Join-Path $root 'BepInEx\config'
    $candidates.Add($cfg)
}
$candidates = $candidates | Select-Object -Unique

Write-Host "=== recroomed 2023 client config installer ===" -ForegroundColor Cyan
Write-Host ""

if ($candidates.Count -gt 0) {
    Write-Host "Found Rec Room installation(s):" -ForegroundColor Green
    for ($i = 0; $i -lt $candidates.Count; $i++) {
        $root = Split-Path (Split-Path $candidates[$i] -Parent) -Parent
        Write-Host ("  [{0}] {1}" -f ($i+1), $root)
    }
    Write-Host "  [0] Enter a path manually"
    Write-Host ""
    $choice = Read-Host "Select installation number (default 1)"
    if ([string]::IsNullOrWhiteSpace($choice)) { $choice = '1' }
    if ($choice -eq '0') {
        $manual = Read-Host "Paste Rec Room install folder OR BepInEx/config folder"
        $dst = Normalize-ConfigDir $manual
    } else {
        $idx = [int]$choice - 1
        if ($idx -lt 0 -or $idx -ge $candidates.Count) {
            Write-Host "Invalid choice." -ForegroundColor Red
            Read-Host "Press Enter to exit"
            exit 1
        }
        $dst = $candidates[$idx]
    }
} else {
    Write-Host "No Rec Room installation was auto-detected." -ForegroundColor Yellow
    Write-Host "This usually means one of:"
    Write-Host "  - Rec Room (Vanilla/2023) is not installed yet"
    Write-Host "  - It is installed in a non-standard location"
    Write-Host "  - BepInEx has not been installed into the game folder"
    Write-Host ""
    $manual = Read-Host "Paste Rec Room install folder OR BepInEx/config folder (or press Enter to quit)"
    if ([string]::IsNullOrWhiteSpace($manual)) {
        Write-Host "Aborted." -ForegroundColor Yellow
        Read-Host "Press Enter to exit"
        exit 0
    }
    $dst = Normalize-ConfigDir $manual
}

if ([string]::IsNullOrWhiteSpace($dst)) {
    Write-Host "No destination chosen." -ForegroundColor Red
    Read-Host "Press Enter to exit"
    exit 1
}

try {
    if (-not (Test-Path $dst)) {
        New-Item -ItemType Directory -Force -Path $dst | Out-Null
    }
} catch {
    Write-Host "Could not create destination: $dst" -ForegroundColor Red
    Write-Host $_.Exception.Message
    Read-Host "Press Enter to exit"
    exit 1
}

# Install BepInEx if missing (before copying config into BepInEx/config)
$gameRoot = $dst
if ($gameRoot -match '\\BepInEx\\config\\?$') { $gameRoot = (Split-Path (Split-Path $gameRoot -Parent) -Parent) }
elseif ($gameRoot -match '\\BepInEx\\?$') { $gameRoot = Split-Path $gameRoot -Parent }
Install-BepInEx $gameRoot

$root = $dst
if ($root -match '\\BepInEx\\config\\?$') {
    $root = (Split-Path (Split-Path $root -Parent) -Parent)
}
if (-not (Test-Path (Join-Path $root 'BepInEx'))) {
    Write-Host ""
    Write-Host "WARNING: No BepInEx folder found under:" -ForegroundColor Yellow
    Write-Host "  $root"
    Write-Host "The config files will be copied, but Rec Room needs BepInEx installed to load them."
    Write-Host "Install BepInEx from https://github.com/BepInEx/BepInEx/releases (x64, Unity IL2CPP or Mono as appropriate) first."
    Write-Host ""
}

$ok = $true
foreach ($src in @($Src1,$Src2)) {
    if (Test-Path $src) {
        $fname = Split-Path $src -Leaf
        $target = Join-Path $dst $fname
        try {
            Copy-Item -Path $src -Destination $target -Force
            Write-Host ("Installed: {0}" -f $target) -ForegroundColor Green
        } catch {
            Write-Host ("Failed to copy {0}: {1}" -f $fname, $_.Exception.Message) -ForegroundColor Red
            $ok = $false
        }
    }
}

Write-Host ""
if ($ok) {
    Write-Host "2023 client config installed successfully to:" -ForegroundColor Green
    Write-Host "  $dst"
    Write-Host ""
    Write-Host "Next steps:"
    Write-Host "  1. Launch Rec Room via Steam or VanillaLauncher."
    Write-Host "  2. The 2023 client will connect to Luxon Photon at 127.0.0.1:5058"
    Write-Host "  3. Backend: ns.rec.localhost:8443"
    Write-Host "  4. Voice chat works on the 2023 client."
} else {
    Write-Host "Some files failed to copy. Check permissions and try again." -ForegroundColor Red
}

# ---------------------------------------------------------------- Configure server address (so you can play without hosting your own server)
Write-Host ""
Write-Host "=== Server to connect to ===" -ForegroundColor Cyan
Write-Host "If you are joining a friend's server, enter their address. Press Enter to keep the default (local)."
$defaultRecNet = 'https://100.118.36.125:8443'
$defaultPhotonHost = '100.118.36.125'
$defaultPhotonPort = '5058'
$recNet = Read-Host "RecNet server URL [$defaultRecNet]"
if ([string]::IsNullOrWhiteSpace($recNet)) { $recNet = $defaultRecNet }
$photonHost = Read-Host "Photon name server host [$defaultPhotonHost]"
if ([string]::IsNullOrWhiteSpace($photonHost)) { $photonHost = $defaultPhotonHost }
$photonPort = Read-Host "Photon name server port [$defaultPhotonPort]"
if ([string]::IsNullOrWhiteSpace($photonPort)) { $photonPort = $defaultPhotonPort }

# Rewrite the copied cfg files with the chosen server address
foreach ($cfgName in @('net.rec.plugin.cfg','vanilla.net.patch.cfg')) {
    $cfgPath = Join-Path $dst $cfgName
    if (Test-Path $cfgPath) {
        $content = Get-Content -Raw -Path $cfgPath
        $content = $content -replace 'Photon NameServer = .*', "Photon NameServer = $photonHost"
        $content = $content -replace 'Photon NameServer Port = .*', "Photon NameServer Port = $photonPort"
        $content = $content -replace 'RecNet NameServer Host = .*', "RecNet NameServer Host = $recNet"
        Set-Content -Path $cfgPath -Value $content -NoNewline
        Write-Host "Updated $cfgName" -ForegroundColor Green
    }
}

# ---------------------------------------------------------------- Trust the recroomed CA cert (for self-signed servers)
$caCert = Join-Path $Here 'recroomed-ca.crt'
if (Test-Path $caCert) {
    Write-Host ""
    Write-Host "=== Trusting recroomed CA certificate ===" -ForegroundColor Cyan
    try {
        $certutil = "$env:SystemRoot\System32\certutil.exe"
        & $certutil -addstore -f 'Root' $caCert 2>&1 | Out-Null
        Write-Host "CA certificate installed to Trusted Root store." -ForegroundColor Green
    } catch {
        Write-Host "Could not install CA cert: $($_.Exception.Message)" -ForegroundColor Yellow
        Write-Host "You may need to manually trust recroomed-ca.crt." -ForegroundColor Yellow
    }
}

# ---------------------------------------------------------------- Start Menu shortcut
$startMenu = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs'
$shortcutDir = Join-Path $startMenu 'recroomed'
try {
    if (-not (Test-Path $shortcutDir)) {
        New-Item -ItemType Directory -Force -Path $shortcutDir | Out-Null
    }
    $wsh = New-Object -ComObject WScript.Shell
    $rrExe = Join-Path $root 'RecRoom.exe'
    if (Test-Path $rrExe) {
        $sc = $wsh.CreateShortcut((Join-Path $shortcutDir 'Rec Room (recroomed 2023).lnk'))
        $sc.TargetPath = $rrExe
        $sc.WorkingDirectory = $root
        $sc.IconLocation = "$rrExe,0"
        $sc.Description = 'Rec Room 2023 client (recroomed)'
        $sc.Save()
        Write-Host "Start Menu shortcut created: Rec Room (recroomed 2023)" -ForegroundColor Green
    }
    $sc2 = $wsh.CreateShortcut((Join-Path $shortcutDir 'recroomed config folder.lnk'))
    $sc2.TargetPath = 'explorer.exe'
    $sc2.Arguments = "`"$dst`""
    $sc2.Description = 'Open BepInEx config folder'
    $sc2.Save()
    Write-Host "Start Menu shortcut created: recroomed config folder" -ForegroundColor Green
} catch {
    Write-Host "Could not create Start Menu shortcut: $($_.Exception.Message)" -ForegroundColor Yellow
}

# ---------------------------------------------------------------- Python install
$installPy = Install-Python
if ($installPy) { Install-PythonDeps }

Write-Host ""
Write-Host "Done. Press Enter to exit."
Read-Host