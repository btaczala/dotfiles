require('config.options')
require('config.pack')
require('config.keymaps')
require('config.diagnostics')
require('config.autocmds')
require('config.lsp')
require('config.dap')

-- smart-splits v3 picks its terminal backend by detection: smart-splits-backend-rex
-- inside Rex (at the edge of nvim's splits, moves and resizes go to the
-- neighboring Rex pane), backend-kitty in kitty, backend-ghostty in Ghostty.
-- config/rex/init.lua and config/kitty/kitty.conf pass ctrl+jkl; and alt+jkl;
-- through while nvim is focused, so the keys reach smart-splits in the first place.
require('smart-splits').setup({
  mux = {
    backend = {
      'smart-splits-backend-rex',
      'smart-splits-backend-kitty',
      'smart-splits-backend-ghostty',
    },
    warn_if_unusable = false, -- plain terminal: no backend, plain window movement
  },
  move = {
    -- stop at the multiplexer's edge; wrap between nvim windows when there is none
    at_edge = function(ctx)
      if not ctx.backend then ctx.wrap() end
    end,
  },
})
-- Claims the `nvim` Ghostty key table (see config/ghostty/config) via
-- AppleScript while nvim runs. A no-op when not running inside Ghostty.
require('smart-splits-backend-ghostty').setup({ key_table = 'nvim' })

require('tint').setup({
  tint = -60,
  saturation = 0.6,
  window_ignore_function = function(winid)
    -- don't dim floating windows (telescope, which-key, claude-code, etc.)
    return vim.api.nvim_win_get_config(winid).relative ~= ''
  end,
})

vim.api.nvim_create_autocmd('User', {
  pattern = 'KittyScrollbackLaunch',
  once = true,
  callback = function() require('kitty-scrollback').setup() end,
})

require('config.neotest')

require('neogit').setup({
  -- Match the global jkl; motion layout inside Neogit's status buffer.
  -- (Neogit binds status + popup mappings buffer-locally, overriding the
  -- global j->h / k->j / l->k / ;->l remaps from keymaps.lua.)
  mappings = {
    status = {
      ['j'] = false,        -- was MoveDown; fall through to global j (left)
      ['k'] = 'MoveDown',   -- jkl; layout: down
      ['l'] = 'MoveUp',     -- jkl; layout: up
    },
    popup = {
      ['l'] = false,        -- free l (now "up"); relocate the log popup
      ['gl'] = 'LogPopup',
    },
  },
})

-- gitsigns must never touch the SMB mounts (see smb_patterns in autocmds.lua):
-- git there is very slow, and gitsigns keeps a uv fs_event watcher open on
-- .git, which over SMB holds a handle on the Windows host and stops git on
-- Windows from taking its index lock. `on_attach = false` is not enough: by
-- the time gitsigns calls it, it has already run git and opened the watcher.
-- It also watches .git/HEAD of the cwd, at setup and on every DirChanged.
-- And plugin/gitsigns.lua calls setup() with defaults when it is sourced.
-- So: the plugin is installed but not :packadd-ed (its plugin/ file never runs
-- before our setup), setup waits until the cwd is off the mounts, attaching is
-- done here only for non-SMB buffers, and the DirChanged hook is wrapped.
do
  local gitsigns_path
  vim.pack.add({ 'https://github.com/lewis6991/gitsigns.nvim' }, {
    load = function(p) gitsigns_path = p.path end,
  })

  local smb_roots = {
    '/Users/bartek/Projects/inmusic/mount_windows/',
    '/Users/bartek/Projects/chamsys/mount_windows/',
  }
  local function on_smb(path)
    if path == '' then return false end
    path = vim.fs.normalize(vim.fn.fnamemodify(path, ':p')) .. '/'
    for _, root in ipairs(smb_roots) do
      if vim.startswith(path, root) then return true end
    end
    return false
  end

  local function setup_gitsigns()
    -- auto_attach off: attaching is done below, so SMB buffers can be skipped
    -- (setup's own attach-to-open-buffers pass would include them).
    vim.opt.runtimepath:append(gitsigns_path)
    require('gitsigns').setup({ auto_attach = false })

    -- gitsigns re-reads the cwd's HEAD on DirChanged; skip that on the mounts
    for _, au in ipairs(vim.api.nvim_get_autocmds({ group = 'gitsigns', event = 'DirChanged' })) do
      local orig = au.callback
      if orig then
        vim.api.nvim_del_autocmd(au.id)
        vim.api.nvim_create_autocmd('DirChanged', {
          group = 'gitsigns',
          callback = function(args)
            if not on_smb(vim.fn.getcwd()) then return orig(args) end
          end,
        })
      end
    end

    local function attach(buf, trigger)
      local name = vim.api.nvim_buf_get_name(buf)
      if name ~= '' and vim.api.nvim_buf_is_loaded(buf) and not on_smb(name) then
        require('gitsigns').attach({ bufnr = buf, trigger = trigger })
      end
    end

    local group = vim.api.nvim_create_augroup('gitsigns_attach_local', {})
    local in_vimgrep = false -- vimgrep loads lots of buffers; don't attach to them
    vim.api.nvim_create_autocmd({ 'QuickFixCmdPre', 'QuickFixCmdPost' }, {
      group = group,
      pattern = '*vimgrep*',
      callback = function(args) in_vimgrep = args.event == 'QuickFixCmdPre' end,
    })
    -- BufFilePost: gitsigns always detaches on BufFilePre
    vim.api.nvim_create_autocmd({ 'BufFilePost', 'BufReadPost', 'BufNewFile', 'BufWritePost' }, {
      group = group,
      callback = function(args)
        if not in_vimgrep then attach(args.buf, args.event) end
      end,
    })
    for _, buf in ipairs(vim.api.nvim_list_bufs()) do
      attach(buf, 'setup')
    end
  end

  if not on_smb(vim.fn.getcwd()) then
    setup_gitsigns()
  else
    vim.api.nvim_create_autocmd('DirChanged', {
      desc = 'Set up gitsigns once the cwd leaves the SMB mounts',
      callback = function()
        if on_smb(vim.fn.getcwd()) then return end
        setup_gitsigns()
        return true -- delete this autocmd
      end,
    })
  end
end

require('claude-code').setup({
  window = {
    position = 'botright vsplit',
    split_ratio = 0.35,
  },
  keymaps = {
    toggle = {
      variants = {
        continue = '<leader>cc',
        resume = '<leader>cr',
        verbose = '<leader>cV',
      },
    },
    window_navigation = false,
    scrolling = true,
  },
})

vim.api.nvim_create_autocmd('TermOpen', {
  pattern = '*claude*',
  callback = function(ev)
    local opts = { noremap = true, silent = true, buffer = ev.buf }
    vim.keymap.set('t', '<C-y>', [[<C-\><C-n>]], opts)
    if vim.env.TERM_PROGRAM == 'ghostty' then
      vim.keymap.set('t', '<C-j>', [[<C-\><C-n><C-w>h]], opts)
      vim.keymap.set('t', '<C-k>', [[<C-\><C-n><C-w>j]], opts)
      vim.keymap.set('t', '<C-l>', [[<C-\><C-n><C-w>k]], opts)
      vim.keymap.set('t', '<C-;>', [[<C-\><C-n><C-w>l]], opts)
    else
      local ss = require('smart-splits')
      vim.keymap.set('t', '<C-j>', function() vim.cmd('stopinsert') ss.move_cursor_left() end, opts)
      vim.keymap.set('t', '<C-k>', function() vim.cmd('stopinsert') ss.move_cursor_down() end, opts)
      vim.keymap.set('t', '<C-l>', function() vim.cmd('stopinsert') ss.move_cursor_up() end, opts)
      vim.keymap.set('t', '<C-;>', function() vim.cmd('stopinsert') ss.move_cursor_right() end, opts)
      vim.keymap.set('t', '<A-j>', function() ss.resize_left() end, opts)
      vim.keymap.set('t', '<A-k>', function() ss.resize_down() end, opts)
      -- ł, not resize: this pane is for typing prose (<Esc> then <A-l> to resize)
      vim.keymap.set('t', '<A-l>', 'ł', opts)
      vim.keymap.set('t', '<A-;>', function() ss.resize_right() end, opts)
    end
  end,
})


