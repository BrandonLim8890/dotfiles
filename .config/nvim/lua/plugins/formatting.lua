-- HubSpot Java Format is what `mvn spotless:apply` runs under the hood. Calling its CLI directly
-- over stdin (~0.2s) instead of through Maven (~10s) makes Java format-on-save behave like prettierd.
-- Jars come from ~/.m2, so a repo needs at least one Maven build before formatting works.
local m2 = vim.env.HOME .. '/.m2/repository/'

-- Highest-version `<artifact_dir>/<ver>/<name>-<ver>.jar` in the local Maven repo.
local function newest_jar(artifact_dir, name, ver_filter)
  local best, best_v
  for _, dir in ipairs(vim.fn.glob(m2 .. artifact_dir .. '/*', false, true)) do
    local ver = vim.fs.basename(dir)
    local jar = ('%s/%s-%s.jar'):format(dir, name, ver)
    local v = vim.version.parse(ver, { strict = false })
    if v and (not ver_filter or ver:find(ver_filter)) and vim.uv.fs_stat(jar) and (not best_v or v > best_v) then
      best, best_v = jar, v
    end
  end
  return best
end

local hsjf_args ---@type string[]|false|nil  nil = not resolved yet, false = jars missing
local function hubspot_java_format_args()
  if hsjf_args == nil then
    local jars = {
      newest_jar('com/hubspot/hubspot-java-format', 'hubspot-java-format'),
      newest_jar('com/google/guava/guava', 'guava', 'jre'),
      newest_jar('com/google/guava/failureaccess', 'failureaccess'),
    }
    hsjf_args = false
    if #jars == 3 then
      hsjf_args = {}
      -- Same exports the jar's manifest declares; needed when it's on -cp rather than run with -jar.
      for _, pkg in ipairs { 'api', 'code', 'file', 'parser', 'tree', 'util' } do
        table.insert(hsjf_args, '--add-exports=jdk.compiler/com.sun.tools.javac.' .. pkg .. '=ALL-UNNAMED')
      end
      -- --fix-imports matches spotless's googleJavaFormat step (removes unused imports, no reorder).
      vim.list_extend(hsjf_args, { '-cp', table.concat(jars, ':'), 'com.hubspot.hubspotjavaformat.Main', '--fix-imports', '-' })
    end
  end
  return hsjf_args or nil
end

return {
  {
    'stevearc/conform.nvim',
    event = { 'BufWritePre' },
    cmd = { 'ConformInfo' },
    -- init runs at startup, before conform lazy-loads, so these commands always exist.
    init = function()
      -- Format on save starts off. :FormatEnable turns it on.
      vim.g.disable_autoformat = true
      vim.api.nvim_create_user_command('FormatDisable', function(args)
        if args.bang then
          vim.b.disable_autoformat = true -- :FormatDisable! = this buffer only
        else
          vim.g.disable_autoformat = true
          vim.b.disable_autoformat = nil
        end
      end, { desc = 'Disable format on save', bang = true })
      vim.api.nvim_create_user_command('FormatEnable', function(args)
        if args.bang then
          vim.b.disable_autoformat = false -- :FormatEnable! = this buffer only
        else
          vim.g.disable_autoformat = false
          vim.b.disable_autoformat = nil
        end
      end, { desc = 'Enable format on save', bang = true })
    end,
    opts = {
      notify_on_error = false,
      format_on_save = function(bufnr)
        -- Toggled with :FormatEnable / :FormatDisable (see init below).
        -- A buffer-local setting (from the ! variants) wins over the global one.
        local disabled = vim.b[bufnr].disable_autoformat
        if disabled == nil then
          disabled = vim.g.disable_autoformat
        end
        if disabled then
          return
        end
        local enabled = {
          python = true,
          lua = true,
          javascript = true,
          typescript = true,
          javascriptreact = true,
          typescriptreact = true,
          html = true,
          css = true,
          json = true,
          jsonc = true,
        }
        local ft = vim.bo[bufnr].filetype
        -- JVM startup: ~0.2s for a normal file, ~0.5s for a 6.5k-line test file.
        if ft == 'java' then
          return { timeout_ms = 2000 }
        end
        if enabled[ft] then
          return { timeout_ms = 500 }
        end
      end,
      default_format_opts = {
        lsp_format = 'fallback',
      },
      formatters_by_ft = {
        python = { 'black' },
        lua = { 'stylua' },
        javascript = { 'prettierd' },
        typescript = { 'prettierd' },
        javascriptreact = { 'prettierd' },
        typescriptreact = { 'prettierd' },
        html = { 'prettierd' },
        css = { 'prettierd' },
        json = { 'prettierd' },
        jsonc = { 'prettierd' },
        -- never: without this, repos not on HSJF would fall back to Metals' formatter, which
        -- doesn't match spotless and would reformat whole files.
        java = { 'hubspot_java_format', lsp_format = 'never' },
      },
      formatters = {
        hubspot_java_format = {
          command = 'java',
          stdin = true,
          args = function()
            return hubspot_java_format_args()
          end,
          -- Only repos that opted into HSJF; others still use google-java-format via spotless.
          condition = function(_, ctx)
            return vim.fs.root(ctx.dirname, '.use-hubspot-java-format') ~= nil and hubspot_java_format_args() ~= nil
          end,
        },
      },
    },
    keys = {
      {
        '<leader>f',
        function()
          require('conform').format { async = true }
        end,
        mode = '',
        desc = '[F]ormat buffer',
      },
    },
  },
}
