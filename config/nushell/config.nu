# Interactive nushell config. Environment lives in env.nu.

$env.config.show_banner = false
$env.config.buffer_editor = "nvim"
$env.config.edit_mode = "emacs"
$env.config.history.max_size = 100_000
$env.config.completions.algorithm = "fuzzy"

# Keep table/syntax colors on normal ANSI palette slots (theme-aware);
# the defaults use a few light_* bright variants.
$env.config.color_config = ($env.config.color_config | merge {
    bool: cyan
    shape_bool: cyan
    shape_nothing: cyan
    shape_external_resolved: yellow_bold
    shape_raw_string: purple
})

# direnv: re-evaluate .envrc on every prompt (same as `direnv hook zsh`)
$env.config.hooks.pre_prompt = (
    $env.config.hooks.pre_prompt | append {||
        if (which direnv | is-empty) { return }
        direnv export json | from json | default {} | load-env
        # direnv hands PATH back as a string; nushell wants a list
        if ($env.PATH | describe) == "string" {
            $env.PATH = ($env.PATH | split row (char esep))
        }
    }
)

# Prompt + history: generated into the user autoload dir, which nushell
# sources after this file. Regenerated each start so tool upgrades apply.
let autoload = ($nu.data-dir | path join "vendor/autoload")
mkdir $autoload
if (which starship | is-not-empty) {
    starship init nu | save -f ($autoload | path join "starship.nu")
}
if (which atuin | is-not-empty) {
    atuin init nu | save -f ($autoload | path join "atuin.nu")
}

# Completions
source ($nu.default-config-dir | path join "completions/just.nu")
use ($nu.default-config-dir | path join "completions/git-completions.nu") *
use ($nu.default-config-dir | path join "completions/cmake-completions.nu") *

# Aliases (ls stays nushell's structured `ls`; use ll for eza)
alias gst = git status
alias gup = git pull --rebase
alias gco = git checkout
alias gc = git commit
alias gb = git branch
alias ll = eza -lah --icons=always --git
alias lg = lazygit
alias j = just
alias cat = bat
alias icat = kitty +kitten icat

# Claude Code: separate personal vs work accounts
def --wrapped claude-personal [...args] {
    with-env { CLAUDE_CONFIG_DIR: ($nu.home-dir | path join ".claude") } { ^claude ...$args }
}
def --wrapped claude-work [...args] {
    with-env { CLAUDE_CONFIG_DIR: ($nu.home-dir | path join ".claude-work") } { ^claude ...$args }
}

# Per-OS additions; `source null` is a no-op.
const os_config = if $nu.os-info.name == "windows" { $nu.default-config-dir | path join "windows/config.nu" } else { null }
source $os_config
source ~/dotfiles/config/atuin/init.nu
