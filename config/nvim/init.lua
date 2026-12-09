require('config')
require('vim._core.ui2').enable({
  -- LSP progress (config/lsp.lua) updates often: show it in the ephemeral msg
  -- window instead of overwriting the cmdline; the statusline shows the summary.
  msg = { targets = { progress = 'msg' } },
})

vim.o.exrc = true
