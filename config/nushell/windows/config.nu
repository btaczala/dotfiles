# Windows additions to ../config.nu, sourced from there.

# Over Windows OpenSSH (ConPTY) these escapes make every keystroke add a line.
if 'SSH_CONNECTION' in $env {
    $env.config.shell_integration = {
        osc2: false, osc7: false, osc8: false, osc9_9: false, osc133: false, osc633: false
        reset_application_mode: false
    }
}

const vs_install_path = 'C:\Program Files\Microsoft Visual Studio\2022\Professional'
const mediamaster_path = 'D:\Projects\mediamaster'

# VsDevCmd costs ~2.5s per shell, so it is opt-in: run `load_vs` when a shell
# actually needs cl/link/msbuild. A nested shell already inherits the environment.
# nu cannot source a .bat, so this runs VsDevCmd in cmd and imports whatever it changed.
def --env load_vs [] {
    if 'VSCMD_VER' in $env {
        print $"VS dev environment already loaded \(VSCMD_VER=($env.VSCMD_VER))."
        cd $mediamaster_path
        return
    }
    let marker = '__LOAD_VS_ENV__'
    # cmd writes in the console code page; `complete` hands back binary when that isn't UTF-8.
    let to_text = {|out| $out | into binary | decode utf-8 }
    let before = ^cmd /d /c set | complete | get stdout | do $to_text $in | lines
    # Run from VsDevCmd's own dir: nu escapes embedded quotes MSVC-style, which cmd misreads.
    let run = do {
        cd ($vs_install_path | path join 'Common7\Tools')
        ^cmd /d /c $'.\VsDevCmd.bat -arch=x64 -no_logo && echo ($marker) && set' | complete
    }
    let output = do $to_text $run.stdout | lines
    let split = $output | enumerate | where {|l| ($l.item | str trim) == $marker } | get index
    # Up to the marker is VsDevCmd's own output; after it is the whole environment.
    let devcmd_output = $output | first ($split | get 0? | default ($output | length)) | str join "\n"
    let changed = $output
        | skip (($split | get 0? | default ($output | length)) + 1)
        | where {|line| $line not-in $before }
        | parse --regex '^(?<name>[^=]+)=(?<value>.*)$'
        | where name not-in [PWD FILE_PWD CURRENT_FILE]
        | transpose --header-row --as-record --ignore-titles
    if 'VSCMD_VER' not-in $changed {
        error make --unspanned {msg: $"VS dev shell setup failed:\n($devcmd_output)\n(do $to_text $run.stderr)"}
    }
    load-env ($changed | upsert Path {|r| $r.Path | split row (char esep) })
    cd $mediamaster_path
}
