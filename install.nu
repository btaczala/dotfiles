#!/usr/bin/env nu
# Nushell counterpart of ./install. Extra arguments are passed through to dotbot.

def --wrapped main [...rest] {
    let base = $env.FILE_PWD
    let dotbot_dir = 'dotbot'
    let on_windows = $nu.os-info.name == 'windows'

    cd $base
    ^git submodule update --init --recursive $dotbot_dir
    if $env.LAST_EXIT_CODE != 0 { exit $env.LAST_EXIT_CODE }

    # The brewfile plugin and install.conf.yaml's `if:`/shell steps are POSIX-only.
    let config_args = if $on_windows {
        [-c install.windows.conf.yaml]
    } else {
        [--plugin-dir ($base | path join dotbot-brewfile) -c install.conf.yaml]
    }

    # On Windows `python3` is usually the Microsoft Store stub.
    let candidates = if $on_windows { [python py] } else { [python3 python] }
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
