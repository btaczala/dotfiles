# Environment for nushell. Mirrors zsh/zprofile + zsh/exports.zsh.
# Runs before config.nu, also for non-interactive `nu -c` / login shells.

use std/util "path add"

# Lowest priority first: each `path add` prepends.
if ($nu.os-info.name == "macos") {
    path add /opt/homebrew/bin /opt/homebrew/sbin
    path add /opt/homebrew/opt/llvm/bin
}
path add ($nu.home-dir | path join ".cargo/bin")
path add ($nu.home-dir | path join "dotfiles/bin")
path add ($nu.home-dir | path join ".local/bin")

$env.PYENV_ROOT = ($nu.home-dir | path join ".pyenv")
if ($env.PYENV_ROOT | path join "bin" | path exists) {
    path add ($env.PYENV_ROOT | path join "bin")
    path add ($env.PYENV_ROOT | path join "shims")
}

$env.PATH = ($env.PATH | append ($nu.home-dir | path join ".docker/bin") | uniq)

$env.EDITOR = "nvim"
$env.VISUAL = "nvim"
$env.LANG = "en_US.UTF-8"
$env.LC_ALL = "en_US.UTF-8"
$env.VIFM = ($nu.home-dir | path join "dotfiles/config/vifm/vifmrc")

$env.CMAKE_EXPORT_COMPILE_COMMANDS = "ON"
$env.CMAKE_GENERATOR = "Ninja Multi-Config"
$env.HOMEBREW_NO_ENV_HINTS = "1"
$env.CLAUDE_CODE_TMPDIR = ($nu.home-dir | path join ".local/share/claude/tmp/")

# Without LS_COLORS, nushell falls back to a built-in truecolor scheme made for
# dark backgrounds (pale on Tokyo Night Day). Plain ANSI codes use the
# terminal's palette, so they follow the day/night theme switch.
$env.LS_COLORS = ([
    "di=1;34" "ln=36" "or=31" "mi=31" "ex=1;31" "so=35" "pi=33"
    "bd=1;33" "cd=1;33" "su=1;31" "sg=1;31" "tw=1;34" "ow=1;34"
    "*.tar=35" "*.gz=35" "*.zip=35" "*.xz=35" "*.zst=35" "*.7z=35"
    "*.png=33" "*.jpg=33" "*.jpeg=33" "*.gif=33" "*.svg=33" "*.pdf=33"
    "*.md=32" "*.txt=32" "*.toml=32" "*.yaml=32" "*.yml=32" "*.json=32"
] | str join ":")

# Same as zshrc: fzf's built-in "dark" scheme paints a grey gutter on light themes
let fzf_opts = ($env.FZF_DEFAULT_OPTS? | default "")
if not ($fzf_opts | str contains "--color=16") {
    $env.FZF_DEFAULT_OPTS = ($"($fzf_opts) --color=16" | str trim)
}

$env.STARSHIP_CONFIG = ($nu.home-dir | path join "dotfiles/config/starship.toml")

if ($env.TERM_PROGRAM? == "rex") {
    $env.CLAUDE_CODE_FORCE_TERMINAL_IMAGES = "1"
}

# Per-OS additions; `source null` is a no-op.
const os_env = if $nu.os-info.name == "windows" { $nu.default-config-dir | path join "windows/env.nu" } else { null }
source $os_env
