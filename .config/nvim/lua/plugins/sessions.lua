return {
  'olimorris/persisted.nvim',
  event = 'BufReadPre',
  -- init, not config: the autocmd must exist even before persisted lazy-loads.
  init = function()
    -- Don't save dap-ui's buffers into sessions. A restored "[dap-repl-N]" is an empty
    -- copy, and next to nvim-dap's real REPL it makes dap-ui's bufnr("dap-repl")
    -- lookup ambiguous (-1), which crashes dap-ui on open.
    vim.api.nvim_create_autocmd('User', {
      pattern = 'PersistedSavePre',
      callback = function()
        if package.loaded.dapui then
          require('dapui').close()
        end
        for _, buf in ipairs(vim.api.nvim_list_bufs()) do
          local name = vim.fs.basename(vim.api.nvim_buf_get_name(buf))
          if name:match '^%[dap%-repl%-%d+%]$' or name:match '^DAP %a+$' then
            pcall(vim.api.nvim_buf_delete, buf, { force = true })
          end
        end
      end,
    })
  end,
  opts = {
    use_git_branch = true,
  },
  keys = {
    {
      '<leader>Sl',
      '<cmd>Persisted load<cr>',
      desc = 'Load session (current dir)',
    },
    {
      '<leader>SL',
      '<cmd>Persisted load_last<cr>',
      desc = 'Load last session',
    },
    {
      '<leader>Ss',
      '<cmd>Persisted save<cr>',
      desc = 'Save session',
    },
    {
      '<leader>St',
      '<cmd>Persisted toggle<cr>',
      desc = 'Toggle session persistence',
    },
    {
      '<leader>sp',
      '<cmd>Telescope persisted<cr>',
      desc = 'Find session',
    },
    {
      '<leader>Sd',
      '<cmd>Persisted delete<cr>',
      desc = 'Delete session',
    },
    {
      '<leader>SD',
      '<cmd>Persisted delete_current<cr>',
      desc = 'Delete current session',
    },
  },
}
