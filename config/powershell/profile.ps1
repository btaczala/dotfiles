# Git for Windows' less ships no terminfo db, so an exotic TERM (e.g. xterm-kitty)
# makes it warn "terminal is not fully functional" on every paged command.
$env:TERM = 'xterm-256color'

$env:CONAN_HOME = 'D:\.conan2'
$env:SCCACHE_DIR = 'D:\.sccache'
$env:SCCACHE_CACHE_SIZE = '100G'
$env:QTIFWDIR = 'D:\Qt\Tools\QtInstallerFramework\4.7\bin'
$env:CLAUDE_CODE_USE_POWERSHELL_TOOL = '1'

$vsInstallPath = 'C:\Program Files\Microsoft Visual Studio\2022\Professional'
$mediaMasterPath = 'D:\Projects\mediamaster'

# Skip entries already present so re-sourcing the profile doesn't stack duplicates.
# The VS Installer dir is here because VsDevCmd.bat invokes bare `vswhere`.
$havePath = $env:Path -split ';' | ForEach-Object { $_.TrimEnd('\') }
foreach ($p in @(
        'C:\Users\bartek\scoop\persist\cygwin\root\bin'
        'C:\Users\bartek\.local\bin'
        "${env:ProgramFiles(x86)}\Microsoft Visual Studio\Installer"
        $env:QTIFWDIR
    )) {
    if ($p -and $havePath -notcontains $p.TrimEnd('\')) { $env:Path += ";$p" }
}

# VsDevCmd costs ~2.5s per shell, so it is opt-in: run `load_vs` when a shell
# actually needs cl/link/msbuild. A nested shell already inherits the environment.
function load_vs {
    if ($env:VSCMD_VER) {
        Write-Host "VS dev environment already loaded (VSCMD_VER=$env:VSCMD_VER)."
        Set-Location $mediaMasterPath
        return
    }
    Import-Module (Join-Path $vsInstallPath 'Common7\Tools\Microsoft.VisualStudio.DevShell.dll')
    # StartInPath: land in the mediamaster checkout rather than wherever the shell was.
    $devShellOutput = Enter-VsDevShell -VsInstallPath $vsInstallPath `
        -DevCmdArguments '-arch=x64' -StartInPath $mediaMasterPath *>&1
    if (-not $env:VSCMD_VER) {
        Write-Warning "VS dev shell setup failed:`n$($devShellOutput -join "`n")"
    }
    # Ahead of the VS LLVM folder, whose older clangd would win otherwise.
    $env:Path = "$env:LOCALAPPDATA\Microsoft\WinGet\Links;$env:Path"
}
Set-Alias pw_load_vs load_vs  # the old name

Import-Module posh-git
Import-Module PSFzf
Set-PsFzfOption -PSReadlineChordProvider 'Ctrl+t' -PSReadlineChordReverseHistory 'Ctrl+r'
# Option+Backspace; terminals that send it as ESC ^H come through with Ctrl set as well.
Set-PSReadLineKeyHandler -Chord 'Alt+Backspace', 'Ctrl+Alt+Backspace', 'Ctrl+Alt+h' -Function BackwardKillWord
oh-my-posh init pwsh --config ~/bartek_posh.json | Invoke-Expression

Register-ArgumentCompleter -Native -CommandName just -ScriptBlock {
    param($wordToComplete, $commandAst, $cursorPosition)

    if ($wordToComplete -like '-*') {
        # Flags: scrape long options from `just --help`
        $help = just --help 2>$null | Out-String
        [regex]::Matches($help, '(?m)(--[a-z][a-z-]+)') |
            ForEach-Object { $_.Groups[1].Value } | Sort-Object -Unique |
            Where-Object { $_ -like "$wordToComplete*" } |
            ForEach-Object { [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterName', $_) }
    }
    else {
        # Recipes: ask just for the list (respects the justfile it finds)
        $recipes = just --summary 2>$null
        if (-not $recipes) { return }
        $recipes -split '\s+' |
            Where-Object { $_ -like "$wordToComplete*" } |
            ForEach-Object { [System.Management.Automation.CompletionResult]::new($_, $_, 'ParameterValue', $_) }
    }
}

function watch {
    param([int]$n = 2, [Parameter(ValueFromRemainingArguments)]$cmd)
    while ($true) {
        Clear-Host
        Write-Host "Every ${n}s: $cmd`n" -ForegroundColor DarkGray
        Invoke-Expression "$cmd"
        Start-Sleep $n
    }
}

# unix `time`: takes either a bare command line or a scriptblock.
#   time cmake --build --preset conan-debug --target MediaMasterUi
#   time { just mm_cmake conan-debug }
function time {
    param([Parameter(Mandatory, ValueFromRemainingArguments)][object[]]$cmd)
    $script = if ($cmd[0] -is [scriptblock]) { $cmd[0] } else {
        $exe = $cmd[0]
        # @() matters: splatting a bare string splats it one character per argument.
        $rest = @($cmd | Select-Object -Skip 1)
        { & $exe @rest }.GetNewClosure()
    }
    $global:LASTEXITCODE = 0
    # Measure-Command eats the pipeline, so the command's own output needs Out-Default.
    $elapsed = Measure-Command { & $script | Out-Default }
    $code = $global:LASTEXITCODE
    Write-Host ("real  {0:hh\:mm\:ss\.fff}  ({1:N2}s)" -f $elapsed, $elapsed.TotalSeconds) -ForegroundColor Cyan
    if ($code -ne 0) { Write-Host "exit  $code" -ForegroundColor Red }
    $global:LASTEXITCODE = $code
}
