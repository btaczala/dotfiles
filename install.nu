#!/usr/bin/env nu
# Nushell counterpart of ./install (macOS/Linux; use install.ps1 on Windows). Extra arguments are passed through to dotbot.

def --wrapped main [...rest] {
    let base = $env.FILE_PWD
    let dotbot_dir = 'dotbot'

    cd $base
    ^git submodule update --init --recursive $dotbot_dir
    if $env.LAST_EXIT_CODE != 0 { exit $env.LAST_EXIT_CODE }

    let config_args = [--plugin-dir ($base | path join dotbot-brewfile) -c install.conf.yaml]

    let candidates = [python3 python]
    let found = $candidates | where {|c| which $c | where type == external | is-not-empty }
    if ($found | is-empty) {
        error make {msg: $"cannot find python \(tried: ($candidates | str join ', ')\)"}
    }
    let python = $found | first

    let dotbot = $base | path join $dotbot_dir bin dotbot
    let args = [-d $base ...$config_args ...$rest]
    print $"($python) ($dotbot) ($args | str join ' ')"
    ^$python $dotbot ...$args
    exit $env.LAST_EXIT_CODE
}
