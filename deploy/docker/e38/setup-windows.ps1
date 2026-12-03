# Installs WSL + Ubuntu and Docker Desktop for the E38 Mission Control Docker build.
# Safe to re-run: anything already installed is skipped.
#
# Run in PowerShell as Administrator:
#   powershell -ExecutionPolicy Bypass -File .\setup-windows.ps1

#Requires -RunAsAdministrator
$ErrorActionPreference = 'Stop'

function Step($msg) { Write-Host "`n==> $msg" -ForegroundColor Cyan }

# wsl.exe prints UTF-16; strip the NUL bytes so the names compare as text.
function Get-WslDistros {
    $out = & wsl.exe -l -q 2>$null
    if ($LASTEXITCODE -ne 0 -or -not $out) { return @() }
    return @($out | ForEach-Object { ($_ -replace "`0", '').Trim() } | Where-Object { $_ })
}

$needReboot = $false

# --- 1. WSL + Ubuntu -----------------------------------------------------------
Step "Checking WSL and Ubuntu"
if ((Get-WslDistros) -contains 'Ubuntu') {
    Write-Host "Ubuntu is already installed."
    wsl.exe --set-version Ubuntu 2 2>$null | Out-Null
} else {
    Write-Host "Installing WSL and Ubuntu..."
    wsl.exe --install -d Ubuntu --no-launch
    $needReboot = $true
}
wsl.exe --set-default-version 2 | Out-Null

# --- 2. Docker Desktop ---------------------------------------------------------
Step "Checking Docker Desktop"
$dockerExe = Join-Path $env:ProgramFiles 'Docker\Docker\Docker Desktop.exe'
if (Test-Path $dockerExe) {
    Write-Host "Docker Desktop is already installed."
} elseif (Get-Command winget -ErrorAction SilentlyContinue) {
    Write-Host "Installing Docker Desktop with winget (accept its prompts)..."
    winget install -e --id Docker.DockerDesktop
} else {
    Write-Host "winget not found. Download Docker Desktop from https://www.docker.com/products/docker-desktop/ and install it." -ForegroundColor Yellow
}

# --- 3. Next steps ---------------------------------------------------------------
Step "Next steps"
$i = 1
if ($needReboot) { Write-Host "$i. Restart Windows."; $i++ }
Write-Host "$i. Open 'Ubuntu' from the Start menu and create your Linux username/password. Wait for the yourname@...:~$ prompt."; $i++
Write-Host "$i. Run this in PowerShell to make Ubuntu the default distro (so Docker connects to it automatically):"
Write-Host "      wsl --set-default Ubuntu"; $i++
Write-Host "$i. Start Docker Desktop. In Settings > Resources > WSL integration, check that Ubuntu is on, then Apply & restart."; $i++
Write-Host "$i. In Ubuntu, run setup-e38.sh, for example:"
Write-Host "      bash /mnt/c/Users/$env:USERNAME/Downloads/setup-e38.sh"
