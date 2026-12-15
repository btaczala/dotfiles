-- Build or run the project the current buffer belongs to: `zig build [run]`
-- for Zig, cmake-tools' :CMakeBuild / :CMakeRun for C/C++. The attached LSP
-- client decides (zls vs clangd/cmake); without one, the nearest build.zig /
-- CMakeLists.txt above the buffer does.

local M = {}

-- compiler/zig.vim's errorformat, minus its noise filters. Lines it does not
-- match stay in the list as plain text, so the source excerpts and the
-- "referenced by" trail show around each jumpable error.
local ZIG_EFM = table.concat({
  '%-G',
  '%-GBuild Summary:%.%#',
  '%E%f:%l:%c: error: %m',
  '%W%f:%l:%c: warning: %m',
  '%I%f:%l:%c: note: %m',
}, ',')

local function detect(buf)
  for _, client in ipairs(vim.lsp.get_clients({ bufnr = buf })) do
    if client.name == 'zls' then return 'zig', client.root_dir end
    if client.name == 'clangd' or client.name == 'cmake' then return 'cmake' end
  end
  local name = vim.api.nvim_buf_get_name(buf)
  local start = name ~= '' and vim.fs.dirname(name) or vim.fn.getcwd()
  local marker = vim.fs.find({ 'build.zig', 'CMakeLists.txt' }, { upward = true, path = start })[1]
  if not marker then return nil end
  if vim.fs.basename(marker) == 'build.zig' then return 'zig', vim.fs.dirname(marker) end
  return 'cmake'
end

local zig_running = false

local function progress(text, status)
  vim.api.nvim_echo({ { text } }, status ~= 'running', {
    id = 'build.zig',
    kind = 'progress',
    source = 'build',
    title = 'zig build',
    status = status,
    percent = status ~= 'running' and 100 or nil,
  })
  vim.cmd.redrawstatus()
end

function M.zig_build(root, args)
  if zig_running then
    vim.notify('zig build is already running', vim.log.levels.WARN)
    return
  end
  zig_running = true
  local cmd = vim.list_extend({ 'zig', 'build' }, args or {})
  progress(vim.fn.fnamemodify(root, ':~'), 'running')

  vim.system(cmd, { cwd = root, text = true }, vim.schedule_wrap(function(res)
    zig_running = false
    local lines = vim.split((res.stderr or '') .. (res.stdout or ''), '\n', { trimempty = true })
    -- zig reports paths relative to the build root; quickfix would read them
    -- against nvim's cwd
    for i, line in ipairs(lines) do
      if line:match('^[^/%s:][^%s:]*:%d+:%d+: ') then lines[i] = root .. '/' .. line end
    end
    vim.fn.setqflist({}, ' ', { title = table.concat(cmd, ' '), lines = lines, efm = ZIG_EFM })

    if res.code == 0 then
      progress('succeeded', 'success')
    else
      progress(('failed (exit %d)'):format(res.code), 'failed')
      vim.cmd('botright copen')
    end
  end))
end

-- `zig build run` in a terminal split at the bottom. Running again reuses the
-- split and kills the previous run. Focus stays in the code window: <C-w>j
-- (or your smart-splits keys) to type into the program.
local run_buf

function M.zig_run(root, args)
  local prev_win = vim.api.nvim_get_current_win()
  local win = run_buf and vim.fn.bufwinid(run_buf) or -1
  if win == -1 then
    vim.cmd('botright 15split')
    win = vim.api.nvim_get_current_win()
  end
  vim.api.nvim_set_current_win(win)

  local old_buf = run_buf
  run_buf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_win_set_buf(win, run_buf)
  vim.fn.jobstart(vim.list_extend({ 'zig', 'build', 'run' }, args or {}), { term = true, cwd = root })
  if old_buf and vim.api.nvim_buf_is_valid(old_buf) then vim.api.nvim_buf_delete(old_buf, { force = true }) end

  vim.api.nvim_set_current_win(prev_win)
end

local function dispatch(zig, cmake_cmd)
  local kind, root = detect(vim.api.nvim_get_current_buf())
  if kind == 'zig' then
    zig(root)
  elseif kind == 'cmake' then
    vim.cmd(cmake_cmd)
  else
    vim.notify('No zls/clangd client and no build.zig or CMakeLists.txt above this buffer', vim.log.levels.WARN)
  end
end

function M.build() dispatch(M.zig_build, 'CMakeBuild') end
function M.run() dispatch(M.zig_run, 'CMakeRun') end

return M
