#!/usr/bin/env pwsh
# PowerShell counterpart of ./install. Extra arguments are passed through to dotbot.

$ErrorActionPreference = 'Stop'

$BaseDir = $PSScriptRoot
$DotbotDir = 'dotbot'
# $IsWindows does not exist in Windows PowerShell 5.1.
$OnWindows = [System.Environment]::OSVersion.Platform -eq 'Win32NT'

Push-Location $BaseDir
try {
    git submodule update --init --recursive $DotbotDir
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }

    # The brewfile plugin and install.conf.yaml's `if:`/shell steps are POSIX-only.
    $dotbotArgs = if ($OnWindows) {
        @('-c', 'install.windows.conf.yaml')
    } else {
        @('--plugin-dir', (Join-Path $BaseDir 'dotbot-brewfile'), '-c', 'install.conf.yaml')
    }

    # On Windows `python3` is usually the Microsoft Store stub.
    $candidates = if ($OnWindows) { @('python', 'py') } else { @('python3', 'python') }
    $python = $candidates |
        Where-Object { Get-Command $_ -CommandType Application -ErrorAction SilentlyContinue } |
        Select-Object -First 1
    if (-not $python) { throw "cannot find python (tried: $($candidates -join ', '))" }

    $dotbot = Join-Path $BaseDir "$DotbotDir/bin/dotbot"
    $allArgs = @('-d', $BaseDir) + $dotbotArgs + $args
    Write-Host "$python $dotbot $($allArgs -join ' ')"
    & $python $dotbot @allArgs
    $code = $LASTEXITCODE

    # The profile is a one-line loader, not a link: shells inside Rex refuse links
    # made without admin rights.
    if ($OnWindows) {
        $profilePath = Join-Path ([Environment]::GetFolderPath('MyDocuments')) 'PowerShell\Microsoft.PowerShell_profile.ps1'
        if (-not (Test-Path $profilePath)) {
            New-Item -ItemType Directory -Force (Split-Path $profilePath) | Out-Null
            Set-Content $profilePath ". '$(Join-Path $BaseDir 'config\powershell\profile.ps1')'"
        }
    }
    exit $code
} finally {
    Pop-Location
}
