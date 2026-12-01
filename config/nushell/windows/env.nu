# Windows additions to ../env.nu, sourced from there.

# Git for Windows' less ships no terminfo db, so an exotic TERM (e.g. xterm-kitty)
# makes it warn "terminal is not fully functional" on every paged command.
$env.TERM = 'xterm-256color'

$env.CONAN_HOME = 'D:\.conan2'
$env.SCCACHE_DIR = 'D:\.sccache'
$env.SCCACHE_CACHE_SIZE = '100G'
$env.QTIFWDIR = 'D:\Qt\Tools\QtInstallerFramework\4.7\bin'
$env.CLAUDE_CODE_USE_POWERSHELL_TOOL = '1'

# The VS Installer dir is here because VsDevCmd.bat invokes bare `vswhere`.
use std/util "path add"
path add --append ...[
    'C:\Users\bartek\scoop\persist\cygwin\root\bin'
    'C:\Users\bartek\.local\bin'
    ($env.'ProgramFiles(x86)' | path join 'Microsoft Visual Studio\Installer')
    $env.QTIFWDIR
]
$env.PATH = $env.PATH | uniq

# The prompt is starship (set up in ../config.nu, shared with macOS). Remove the
# oh-my-posh script older versions of this file generated: its One Dark hex
# colors were unreadable on light terminal themes.
rm --force ($nu.data-dir | path join 'vendor\autoload\oh-my-posh.nu')
