-- debug.lua
--
-- Shows how to use the DAP plugin to debug your code.
--
-- Primarily focused on configuring the debugger for Go, but can
-- be extended to other languages as well. That's why it's called
-- kickstart.nvim and not kitchen-sink.nvim ;)

---@module 'lazy'
---@type LazySpec
return {
  -- NOTE: Yes, you can install new plugins here!
  'mfussenegger/nvim-dap',
  -- NOTE: And you can specify dependencies as well
  dependencies = {
    -- Creates a beautiful debugger UI
    'rcarriga/nvim-dap-ui',

    -- Required dependency for nvim-dap-ui
    'nvim-neotest/nvim-nio',

    -- Installs the debug adapters for you
    'mason-org/mason.nvim',
    'jay-babu/mason-nvim-dap.nvim',

    -- Strips comments and trailing commas from .vscode/launch.json (see config below)
    'nvim-lua/plenary.nvim',

    -- Shows variable values inline next to the code while stopped
    { 'theHamsta/nvim-dap-virtual-text', opts = {} },
  },
  -- <leader>x, not <leader>d: <leader>d is "delete without yank" (keymaps.lua).
  -- Letters follow LazyVim's dap extra, except o = over / O = out.
  keys = {
    {
      '<leader>xc',
      function()
        require('dap').continue()
      end,
      desc = 'Debug: Start/Continue',
    },
    {
      '<leader>xi',
      function()
        require('dap').step_into()
      end,
      desc = 'Debug: Step Into',
    },
    {
      '<leader>xo',
      function()
        require('dap').step_over()
      end,
      desc = 'Debug: Step Over',
    },
    {
      '<leader>xO',
      function()
        require('dap').step_out()
      end,
      desc = 'Debug: Step Out',
    },
    {
      '<leader>xb',
      function()
        require('dap').toggle_breakpoint()
      end,
      desc = 'Debug: Toggle Breakpoint',
    },
    {
      '<leader>xB',
      function()
        require('dap').set_breakpoint(vim.fn.input 'Breakpoint condition: ')
      end,
      desc = 'Debug: Set Breakpoint',
    },
    -- Toggle to see last session result. Without this, you can't see session output in case of unhandled exception.
    {
      '<leader>xu',
      function()
        require('dapui').toggle()
      end,
      desc = 'Debug: See last session result.',
    },
    -- Both use the expression under the cursor, or the visual selection.
    {
      '<leader>xe',
      function()
        require('dapui').eval()
      end,
      mode = { 'n', 'x' },
      desc = 'Debug: Evaluate expression',
    },
    {
      '<leader>xw',
      function()
        require('dapui').elements.watches.add()
      end,
      mode = { 'n', 'x' },
      desc = 'Debug: Watch expression',
    },
  },
  config = function()
    local dap = require 'dap'
    local dapui = require 'dapui'

    require('mason-nvim-dap').setup {
      -- Makes a best effort to setup the various debuggers with
      -- reasonable debug configurations
      automatic_installation = true,

      -- You can provide additional configuration to the handlers,
      -- see mason-nvim-dap README for more information
      handlers = {},

      -- You'll need to check that you have the required things installed
      -- online, please don't ask me how to install them :)
      ensure_installed = {
        -- Update this to ensure that you have the debuggers for the langs you want
        'js',
      },
    }

    -- Dap UI setup
    -- For more information, see |:help nvim-dap-ui|
    ---@diagnostic disable-next-line: missing-fields
    dapui.setup {
      -- Set icons to characters that are more likely to work in every terminal.
      --    Feel free to remove or use ones that you like more! :)
      --    Don't feel like these are good choices.
      icons = { expanded = '▾', collapsed = '▸', current_frame = '*' },
      ---@diagnostic disable-next-line: missing-fields
      controls = {
        icons = {
          pause = '⏸',
          play = '▶',
          step_into = '⏎',
          step_over = '⏭',
          step_out = '⏮',
          step_back = 'b',
          run_last = '▶▶',
          terminate = '⏹',
          disconnect = '⏏',
        },
      },
    }

    -- Change breakpoint icons
    -- vim.api.nvim_set_hl(0, 'DapBreak', { fg = '#e51400' })
    -- vim.api.nvim_set_hl(0, 'DapStop', { fg = '#ffcc00' })
    -- local breakpoint_icons = vim.g.have_nerd_font
    --     and { Breakpoint = '', BreakpointCondition = '', BreakpointRejected = '', LogPoint = '', Stopped = '' }
    --   or { Breakpoint = '●', BreakpointCondition = '⊜', BreakpointRejected = '⊘', LogPoint = '◆', Stopped = '⭔' }
    -- for type, icon in pairs(breakpoint_icons) do
    --   local tp = 'Dap' .. type
    --   local hl = (type == 'Stopped') and 'DapStop' or 'DapBreak'
    --   vim.fn.sign_define(tp, { text = icon, texthl = hl, numhl = hl })
    -- end

    -- .vscode/launch.json entries show up in the dap.continue() picker after the
    -- divider below. nvim-dap reads the file by itself (load_launchjs is deprecated),
    -- but its decoder rejects the trailing commas VS Code allows.
    local vscode = require 'dap.ext.vscode'
    vscode.json_decode = function(str)
      return vim.json.decode(require('plenary.json').json_strip_comments(str))
    end
    -- It also only looks in <cwd>/.vscode, so search up from the current file instead.
    dap.providers.configs['dap.launch.json'] = function(bufnr)
      local root = vim.fs.root(bufnr, function(name, path)
        return name == '.vscode' and vim.uv.fs_stat(path .. '/.vscode/launch.json') ~= nil
      end) or vim.fn.getcwd()
      local ok, configs = pcall(vscode.getconfigs, root .. '/.vscode/launch.json')
      if not ok then
        vim.notify_once("Can't read launch.json:\n" .. configs, vim.log.levels.WARN, { title = 'DAP' })
        return {}
      end
      -- Like VS Code, ${workspaceFolder} is the folder holding .vscode, not nvim's cwd.
      local function expand(value)
        if type(value) == 'string' then
          return (value:gsub('%${workspaceFolder}', function()
            return root
          end))
        elseif type(value) == 'table' then
          for k, v in pairs(value) do
            value[k] = expand(v)
          end
        end
        return value
      end
      for _, config in ipairs(configs) do
        expand(config)
        config.cwd = config.cwd or root
      end
      return configs
    end

    dap.listeners.after.event_initialized['dapui_config'] = dapui.open
    dap.listeners.before.event_terminated['dapui_config'] = dapui.close
    dap.listeners.before.event_exited['dapui_config'] = dapui.close

    -- JavaScript / TypeScript via vscode-js-debug (Mason package: js-debug-adapter)
    -- mason-nvim-dap has no default handler for it, so wire it up manually.
    -- Same adapter types as nvim-dap-vscode-js registers, so launch.json files from VS Code work.
    -- VS Code's `node` and `chrome` are aliases js-debug itself doesn't know, so rewrite them.
    local js_debug_aliases = { node = 'pwa-node', chrome = 'pwa-chrome' }
    for _, adapter_type in ipairs { 'pwa-node', 'node', 'pwa-chrome', 'chrome', 'node-terminal' } do
      dap.adapters[adapter_type] = {
        type = 'server',
        host = '127.0.0.1',
        port = '${port}',
        executable = {
          command = 'js-debug-adapter',
          -- Pin the host: by default it listens on "localhost", which can resolve to ::1
          -- and then refuse the 127.0.0.1 connection above.
          args = { '${port}', '127.0.0.1' },
        },
        enrich_config = function(config, on_config)
          local real_type = js_debug_aliases[config.type]
          if real_type then
            config = vim.deepcopy(config)
            config.type = real_type
          end
          on_config(config)
        end,
      }
    end

    for _, language in ipairs { 'javascript', 'typescript', 'javascriptreact', 'typescriptreact' } do
      dap.configurations[language] = {
        {
          type = 'pwa-node',
          request = 'launch',
          name = 'Launch file',
          program = '${file}',
          cwd = '${workspaceFolder}',
        },
        {
          type = 'pwa-node',
          request = 'attach',
          name = 'Attach to process',
          processId = require('dap.utils').pick_process,
          cwd = '${workspaceFolder}',
        },
      }
    end

    -- Debug the current test file under jest or mocha. "Launch file" can't do this:
    -- plain `node` doesn't define `test`/`describe`. Paths resolve from the nearest
    -- package.json, not nvim's cwd, so it works in nested repos.
    local function project_root()
      return vim.fs.root(0, 'package.json') or vim.fn.getcwd()
    end

    -- Carry over `--require x` / `-r x` from the project's `npm test` script
    -- (e.g. express needs `--require test/support/env`).
    local function mocha_requires(root)
      local ok, pkg = pcall(function()
        return vim.json.decode(table.concat(vim.fn.readfile(root .. '/package.json'), '\n'))
      end)
      local script = ok and pkg.scripts and pkg.scripts.test or ''
      local args = {}
      for flag, value in script:gmatch '(%-%-?r%a*)%s+(%S+)' do
        if flag == '--require' or flag == '-r' then
          vim.list_extend(args, { '--require', value })
        end
      end
      return args
    end

    for _, language in ipairs { 'javascript', 'typescript' } do
      vim.list_extend(dap.configurations[language], {
        {
          type = 'pwa-node',
          request = 'launch',
          name = 'Debug jest test file',
          cwd = project_root,
          program = function()
            return project_root() .. '/node_modules/jest/bin/jest.js'
          end,
          -- --runInBand keeps tests in the process the debugger is attached to.
          args = { '--runInBand', '--coverage=false', '${file}' },
          console = 'integratedTerminal',
          skipFiles = { '<node_internals>/**' },
        },
        {
          type = 'pwa-node',
          request = 'launch',
          name = 'Debug mocha test file',
          cwd = project_root,
          -- _mocha runs in-process; bin/mocha may re-spawn node.
          program = function()
            return project_root() .. '/node_modules/mocha/bin/_mocha'
          end,
          args = function()
            local args = mocha_requires(project_root())
            vim.list_extend(args, { '--timeout', '0', vim.fn.expand '%:p' })
            return args
          end,
          console = 'integratedTerminal',
          skipFiles = { '<node_internals>/**' },
        },
      })
    end

    -- Node strips TS types natively, which "Launch file" relies on. tsx also handles
    -- enums, namespaces, tsconfig paths and extensionless imports.
    for _, language in ipairs { 'typescript', 'typescriptreact' } do
      table.insert(dap.configurations[language], 2, {
        type = 'pwa-node',
        request = 'launch',
        name = 'Launch file (tsx)',
        runtimeExecutable = 'npx',
        runtimeArgs = { '--yes', 'tsx' },
        program = '${file}',
        cwd = '${workspaceFolder}',
        sourceMaps = true,
        skipFiles = { '<node_internals>/**', '**/node_modules/**' },
      })
    end

    -- Picker label only: launch.json entries are listed right after it.
    for _, language in ipairs { 'javascript', 'typescript', 'javascriptreact', 'typescriptreact' } do
      table.insert(dap.configurations[language], {
        name = '----- ↓ launch.json configs ↓ -----',
        type = '',
        request = 'launch',
      })
    end
  end,
}
