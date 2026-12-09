-- gitsigns.nvim is added in lua/config/init.lua (kept off the SMB mounts)
vim.pack.add({
  'https://github.com/folke/tokyonight.nvim',
  'https://github.com/folke/which-key.nvim',
  'https://github.com/f-person/auto-dark-mode.nvim',
  'https://github.com/nvim-treesitter/nvim-treesitter',
  { src = 'https://github.com/mrjones2014/smart-splits.nvim', version = 'v3.0.0' },
  'https://github.com/smart-splits-nvim/backend-kitty',
  'https://github.com/rawnly/smart-splits-backend-rex',
  'https://github.com/nvim-lua/plenary.nvim',
  'https://github.com/Civitasv/cmake-tools.nvim',
  'https://github.com/nvim-telescope/telescope.nvim',
  'https://github.com/nvim-telescope/telescope-ui-select.nvim',
  -- blink.cmp v2 (main) requires blink.lib
  'https://github.com/saghen/blink.lib',
  'https://github.com/saghen/blink.cmp',
  'https://github.com/dchinmay2/clangd_extensions.nvim',
  'https://github.com/nvim-tree/nvim-web-devicons',
  'https://github.com/MeanderingProgrammer/render-markdown.nvim',
  'https://github.com/mikesmithgh/kitty-scrollback.nvim',
  'https://github.com/nvim-neotest/nvim-nio',
  'https://github.com/nvim-neotest/neotest',
  'https://github.com/orjangj/neotest-ctest',
  'https://github.com/greggh/claude-code.nvim',
  'https://github.com/levouh/tint.nvim',
  'https://github.com/NeogitOrg/neogit',
  'https://github.com/mfussenegger/nvim-dap',
  'https://github.com/rcarriga/nvim-dap-ui',
  'https://github.com/theHamsta/nvim-dap-virtual-text',
  'https://github.com/smart-splits-nvim/backend-ghostty',
})

-- :PackUpdate updates every plugin to its latest version and opens a review
-- buffer first (:write applies, :quit cancels). :PackUpdate! skips the review.
vim.api.nvim_create_user_command('PackUpdate', function(opts)
  vim.pack.update(nil, { force = opts.bang })
end, { bang = true, desc = 'Update all plugins (! to skip review)' })
