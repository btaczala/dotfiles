-- zig fmt on save, done by zls (it formats in-process, no `zig fmt` subprocess).
-- The runtime ftplugin (loaded before this) already sets the Zig style and
-- `:compiler zig_build`, so `:make` runs `zig build` and `:make test` runs `zig build test`.
local buf = vim.api.nvim_get_current_buf()
vim.api.nvim_create_autocmd('BufWritePre', {
    group = vim.api.nvim_create_augroup('zig_fmt_' .. buf, { clear = true }),
    buffer = buf,
    callback = function(ev)
        if #vim.lsp.get_clients({ bufnr = ev.buf, name = 'zls' }) == 0 then return end
        vim.lsp.buf.format({ bufnr = ev.buf, name = 'zls', timeout_ms = 1000 })
    end,
})
