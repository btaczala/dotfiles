-- zls finds `zig` on PATH. Keep both on the same minor version (both come from Homebrew).
-- Build-on-save diagnostics turn on by themselves when build.zig declares a `check` step:
--   const check = b.step("check", "Check if it compiles");
--   check.dependOn(&exe.step); -- the compile step, not the install step
return {
    cmd = { 'zls' },
    filetypes = { 'zig', 'zir' },
    root_markers = { { 'zls.json', 'build.zig' }, '.git' },
    settings = {
        zls = {
            semantic_tokens = 'full',
        },
    },
}
