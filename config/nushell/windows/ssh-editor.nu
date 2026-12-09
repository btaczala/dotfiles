# buffer_editor over SSH (see config.nu): Ctrl+O returns to the same line without a new
# prompt, so the pre_prompt reset never runs; reset the keyboard modes as soon as nvim exits.
def --wrapped main [...args: string] {
    ^nvim ...$args
    print -n "\e[<99u\e[=0u\e[>4m"
}
