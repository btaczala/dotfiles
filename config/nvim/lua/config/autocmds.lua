local blink = require('blink.cmp')
-- v2 has no prebuilt release yet: builds the fuzzy matcher with cargo, a no-op once built for this commit.
blink.build():pwait()
blink.setup({
    keymap = { preset = 'super-tab', ['<CR>'] = { 'accept', 'fallback' } },
    sources = {
        default = { 'lsp', 'path', 'snippets', 'buffer' },
    },
    fuzzy = { implementation = 'prefer_rust' },
})

local smb_patterns = {
    '/Users/bartek/Projects/inmusic/mount_windows/*',
    '/Users/bartek/Projects/chamsys/mount_windows/*',
}

vim.api.nvim_create_autocmd({ 'BufRead', 'BufNewFile' }, {
    pattern = smb_patterns,
    callback = function() vim.opt_local.backupcopy = 'yes' end,
})

vim.api.nvim_create_autocmd('BufWritePre', {
    pattern = smb_patterns,
    callback = function() vim.opt.fsync = false end,
})

vim.api.nvim_create_autocmd('BufWritePost', {
    pattern = smb_patterns,
    callback = function() vim.opt.fsync = true end,
})

vim.api.nvim_create_autocmd('FileChangedShell', {
    pattern = smb_patterns,
    callback = function() vim.v.fcs_choice = '' end,
})

-- Highlight BDD keywords in comments like TODO/FIXME, each in its own color.
-- Scheduled because the built-in Syntax autocmd (registered after user config)
-- clears syntax before sourcing the syntax file, which would wipe a match
-- defined synchronously.
local bdd_keywords = {
    bddGiven = { keyword = 'Given', link = 'DiagnosticInfo' },
    bddWhen = { keyword = 'When', link = 'DiagnosticWarn' },
    bddThen = { keyword = 'Then', link = 'DiagnosticOk' },
}

-- Pill style: the source group's fg becomes the background, with the editor
-- background as text color (falling back to a plain link if colors missing).
local function bdd_link_highlights()
    local normal = vim.api.nvim_get_hl(0, { name = 'Normal' })
    for group, spec in pairs(bdd_keywords) do
        local src = vim.api.nvim_get_hl(0, { name = spec.link, link = false })
        if src.fg and normal.bg then
            vim.api.nvim_set_hl(0, group, { fg = normal.bg, bg = src.fg, bold = true })
        else
            vim.api.nvim_set_hl(0, group, { link = spec.link })
        end
    end
end

vim.api.nvim_create_autocmd('Syntax', {
    group = vim.api.nvim_create_augroup('bdd_keywords', {}),
    callback = function(ev)
        vim.schedule(function()
            if not vim.api.nvim_buf_is_valid(ev.buf) then return end
            vim.api.nvim_buf_call(ev.buf, function()
                for group, spec in pairs(bdd_keywords) do
                    vim.cmd(('syntax match %s /\\<%s:/ contained containedin=.*Comment.*'):format(group, spec.keyword))
                end
            end)
        end)
    end,
})

vim.api.nvim_create_autocmd('ColorScheme', {
    group = 'bdd_keywords',
    callback = bdd_link_highlights,
})
bdd_link_highlights()

vim.api.nvim_create_autocmd('CursorHold', {
    callback = function()
        vim.diagnostic.open_float(nil, { focus = false })
    end,
})

require('which-key').setup()
require('telescope').setup({ extensions = { ['ui-select'] = {} } })
require('telescope').load_extension('ui-select')
require('cmake-tools').setup({
  cmake_dap_configuration = {
    name = 'Launch (CMake target)',
    type = 'lldb',
    request = 'launch',
    stopOnEntry = false,
  },
})
-- A preset unsetting an inherited var ("CMAKE_BUILD_TYPE": null, e.g. for
-- Ninja Multi-Config) decodes to vim.NIL, which cmake-tools passes on as
-- `--config <userdata>` and table.concat chokes on. Treat it as unset.
do
  local Preset = require('cmake-tools.preset')
  local get_build_type = Preset.get_build_type
  function Preset:get_build_type()
    local build_type = get_build_type(self)
    return build_type ~= vim.NIL and build_type or 'Debug'
  end
end
require('clangd_extensions').setup({})
require('render-markdown').setup({})

-- tokyonight gives `inline code` in markdown a bright background (which
-- RenderMarkdownCodeInline links to); keep only the foreground colour and
-- make it italic instead.
local function markdown_inline_code_style()
    local hl = vim.api.nvim_get_hl(0, { name = '@markup.raw.markdown_inline', link = false })
    hl.bg = nil
    hl.italic = true
    vim.api.nvim_set_hl(0, '@markup.raw.markdown_inline', hl)
end
vim.api.nvim_create_autocmd('ColorScheme', { callback = markdown_inline_code_style })
markdown_inline_code_style()

require('auto-dark-mode').setup({
    set_dark_mode = function()
        vim.cmd.colorscheme('tokyonight-moon')
    end,
    set_light_mode = function()
        vim.cmd.colorscheme('tokyonight-day')
    end,
})

vim.filetype.add({
    filename = {
        ['justfile'] = 'just',
        ['Justfile'] = 'just',
        ['.justfile'] = 'just',
    },
    pattern = {
        ['.*%.justfile'] = 'just',
    },
})

-- Over SSH into Windows, ConPTY answers DA1 before the client answers the kitty keyboard query, so
-- nvim enables modifyOtherKeys but resets kitty on exit: https://github.com/neovim/neovim/issues/37062
if vim.fn.has('win32') == 1 then
    vim.api.nvim_create_autocmd('VimLeave', {
        callback = function() vim.api.nvim_ui_send('\27[>4;0m') end,
    })
end
