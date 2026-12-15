-- Server configs live in lsp/<name>.lua at the config root.

vim.filetype.add({
    filename = {
        ['justfile'] = 'just',
        ['Justfile'] = 'just',
        ['.justfile'] = 'just',
    },
    pattern = {
        ['.*%.justfile'] = 'just',
        ['.*%.yaml'] = {
            priority = -math.huge,
            function(_, bufnr)
                local first_line = vim.api.nvim_buf_get_lines(bufnr, 0, 1, false)[1] or ''
                if first_line:match('^esphome:') then
                    return 'yaml.esphome'
                end
            end,
        },
    },
})

-- Re-emit LSP work-done progress as native progress messages (nvim_echo
-- kind='progress'). The default 'statusline' already shows them via
-- vim.ui.progress_status() ("42%(2)"), and ui2 routes them to its msg window
-- (see init.lua). Ids are per client+token so concurrent servers don't clash.
do
    local group = vim.api.nvim_create_augroup('config.lsp_progress', {})
    local active = {} ---@type table<integer, table<string, string>> client_id -> msg id -> title

    local function echo(id, text, title, status, percent)
        vim.api.nvim_echo({ { text } }, false, {
            id = id,
            kind = 'progress',
            source = 'vim.lsp',
            title = title,
            status = status,
            percent = percent,
        })
    end

    vim.api.nvim_create_autocmd('LspProgress', {
        group = group,
        callback = function(ev)
            local client_id, params = ev.data.client_id, ev.data.params
            local value = params.value
            if type(value) ~= 'table' or not value.kind then return end -- not work-done progress

            local client = vim.lsp.get_client_by_id(client_id)
            local id = ('lsp.%d.%s'):format(client_id, params.token)
            local title = ('%s: %s'):format(client and client.name or client_id, value.title or '')
            local done = value.kind == 'end'

            active[client_id] = active[client_id] or {}
            active[client_id][id] = not done and title or nil

            echo(id, value.message or (done and 'done' or ''), title,
                done and 'success' or 'running', done and 100 or value.percentage)
            vim.cmd.redrawstatus()
        end,
    })

    -- A server that stops mid-task never sends 'end': clear its entries so the
    -- statusline doesn't keep a stale percentage.
    vim.api.nvim_create_autocmd('LspDetach', {
        group = group,
        callback = function(ev)
            local client_id = ev.data.client_id
            -- LspDetach is per buffer; only clear once the client itself is gone
            vim.schedule(function()
                local client = vim.lsp.get_client_by_id(client_id)
                if client and not client:is_stopped() then return end
                for id, title in pairs(active[client_id] or {}) do
                    echo(id, 'stopped', title, 'success', 100)
                end
                active[client_id] = nil
                vim.cmd.redrawstatus()
            end)
        end,
    })
end

vim.lsp.enable({
    'lua_ls',
    'cmake',
    'clangd',
    'qmlls',
    'just',
    'ty',
    'esphome_lsp',
    'jsonls',
    'zls',
})
