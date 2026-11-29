-- Line-anchored learning cards written by an agent.
-- Each card is an extmark over a line range with a short end-of-line marker.
-- The active card opens in a hover-style float to the right of the code (or
-- below it when there is no room). Nothing is ever written to the files.
--
-- Deck JSON: { title?, cards = { { file, line, end_line?, kind?, title?, body } } }
--   kind: why | note | risk | todo (default why); body: string or list of lines
local M = {}

local ns = vim.api.nvim_create_namespace 'opencode-learn'
local active_ns = vim.api.nvim_create_namespace 'opencode-learn-active'
local FLOAT_GROUP = 'opencode-learn-float'

local KINDS = {
  why = 'DiagnosticInfo',
  note = 'DiagnosticHint',
  risk = 'DiagnosticWarn',
  todo = 'DiagnosticOk',
}

local function define_hl()
  vim.api.nvim_set_hl(0, 'LearnMarker', { default = true, link = 'Comment' })
  vim.api.nvim_set_hl(0, 'LearnActiveLine', { default = true, link = 'CursorLine' })
end
define_hl()
vim.api.nvim_create_autocmd('ColorScheme', {
  group = vim.api.nvim_create_augroup('opencode-learn-hl', { clear = true }),
  callback = define_hl,
})

local state = { title = nil, cards = {}, idx = 0, win = nil }

local function notify(msg, level)
  vim.notify('Learn: ' .. msg, level or vim.log.levels.INFO)
end

local function icon()
  return vim.g.have_nerd_font and '󰛨 ' or '? '
end

-- Current 0-indexed {start_row, end_row} of a card; follows buffer edits.
local function range(card)
  if not vim.api.nvim_buf_is_valid(card.bufnr) then
    return nil
  end
  local m = vim.api.nvim_buf_get_extmark_by_id(card.bufnr, ns, card.mark, { details = true })
  if not m[1] then
    return nil
  end
  return m[1], math.max(m[1], m[3].end_row or m[1])
end

local function place_marker(i)
  local card = state.cards[i]
  local row, end_row = range(card)
  if not row then
    return
  end
  local hl = i == state.idx and KINDS[card.kind] or 'LearnMarker'
  vim.api.nvim_buf_set_extmark(card.bufnr, ns, row, 0, {
    id = card.mark,
    end_row = end_row,
    end_col = 0,
    virt_text = { { string.format('%s%d/%d', icon(), i, #state.cards), hl } },
    virt_text_pos = 'eol',
  })
end

local function refresh_markers()
  for i = 1, #state.cards do
    place_marker(i)
  end
end

local function close_float()
  pcall(vim.api.nvim_del_augroup_by_name, FLOAT_GROUP)
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    vim.api.nvim_win_close(state.win, true)
  end
  state.win = nil
  for _, card in ipairs(state.cards) do
    if vim.api.nvim_buf_is_valid(card.bufnr) then
      vim.api.nvim_buf_clear_namespace(card.bufnr, active_ns, 0, -1)
    end
  end
end

local function float_config(card, win, title)
  local row, end_row = range(card)
  local info = vim.fn.getwininfo(win)[1]
  local text_width = info.width - info.textoff

  local leftcol, eol = 0, 0
  vim.api.nvim_win_call(win, function()
    leftcol = vim.fn.winsaveview().leftcol
    for _, l in ipairs(vim.api.nvim_buf_get_lines(card.bufnr, row, end_row + 1, false)) do
      eol = math.max(eol, vim.fn.strdisplaywidth(l))
    end
  end)

  local content = vim.fn.strdisplaywidth(title) + 2
  for _, l in ipairs(card.body) do
    content = math.max(content, vim.fn.strdisplaywidth(l))
  end

  -- leave room for the "󰛨 3/7" end-of-line marker
  local col = eol - leftcol + 8
  local right = text_width - col - 2
  local cfg = {
    relative = 'win',
    win = win,
    anchor = 'NW',
    style = 'minimal',
    border = 'rounded',
    title = title,
    title_pos = 'left',
    focusable = true,
    zindex = 45,
  }
  local width
  if right >= 40 then
    width = math.min(right, 80, content)
    cfg.bufpos, cfg.row, cfg.col = { row, 0 }, 0, col
  else
    width = math.min(text_width - 4, 80, content)
    cfg.bufpos, cfg.row, cfg.col = { end_row, 0 }, 1, 2
  end
  width = math.max(width, 20)

  local height = 0
  for _, l in ipairs(card.body) do
    height = height + math.max(1, math.ceil(vim.fn.strdisplaywidth(l) / width))
  end
  cfg.width = width
  cfg.height = math.max(1, math.min(height, 20))
  cfg.hide = end_row + 1 < info.topline or row + 1 > info.botline
  return cfg
end

local function render(i)
  close_float()
  local card = state.cards[i]
  local row, end_row = range(card)
  if not row then
    return
  end
  local win = vim.api.nvim_get_current_win()
  local kind_hl = KINDS[card.kind]
  local title = string.format(' %s · %d/%d%s ', card.kind, i, #state.cards, card.title and (' · ' .. card.title) or '')

  for r = row, end_row do
    vim.api.nvim_buf_set_extmark(card.bufnr, active_ns, r, 0, { line_hl_group = 'LearnActiveLine', number_hl_group = kind_hl })
  end

  local fbuf = vim.api.nvim_create_buf(false, true)
  vim.api.nvim_buf_set_lines(fbuf, 0, -1, false, card.body)
  vim.bo[fbuf].bufhidden = 'wipe'

  local fwin = vim.api.nvim_open_win(fbuf, false, float_config(card, win, title))
  state.win = fwin
  -- filetype inside the float so markdown ftplugins don't touch the code window
  vim.api.nvim_win_call(fwin, function()
    vim.bo[fbuf].filetype = 'markdown'
  end)
  vim.bo[fbuf].modifiable = false
  local wo = vim.wo[fwin]
  wo.wrap = true
  wo.linebreak = true
  wo.conceallevel = 2
  wo.concealcursor = 'n'
  wo.winhighlight = 'FloatBorder:' .. kind_hl .. ',FloatTitle:' .. kind_hl
  vim.keymap.set('n', 'q', close_float, { buffer = fbuf, nowait = true, desc = 'Learn: close card' })

  -- Every callback checks state.win == fwin so stale events from a previous
  -- card (scheduled before it was replaced) never close the new float.
  local group = vim.api.nvim_create_augroup(FLOAT_GROUP, { clear = true })
  vim.api.nvim_create_autocmd({ 'WinScrolled', 'WinResized', 'VimResized' }, {
    group = group,
    callback = function()
      if state.win ~= fwin or not vim.api.nvim_win_is_valid(fwin) or not vim.api.nvim_win_is_valid(win) then
        return
      end
      if vim.api.nvim_win_get_buf(win) ~= card.bufnr or not range(card) then
        return close_float()
      end
      vim.api.nvim_win_set_config(fwin, float_config(card, win, title))
    end,
  })
  vim.api.nvim_create_autocmd('CursorMoved', {
    group = group,
    buffer = card.bufnr,
    callback = function()
      if state.win ~= fwin or vim.api.nvim_get_current_win() ~= win then
        return
      end
      local r = vim.api.nvim_win_get_cursor(win)[1] - 1
      local s, e = range(card)
      if not s or r < s or r > e then
        close_float()
      end
    end,
  })
  vim.api.nvim_create_autocmd({ 'BufEnter', 'WinClosed' }, {
    group = group,
    callback = function()
      vim.schedule(function()
        if state.win ~= fwin then
          return
        end
        if not vim.api.nvim_win_is_valid(fwin) or not vim.api.nvim_win_is_valid(win) or vim.api.nvim_win_get_buf(win) ~= card.bufnr then
          close_float()
        end
      end)
    end,
  })
end

local function is_code_win(w)
  local b = vim.api.nvim_win_get_buf(w)
  return vim.api.nvim_win_get_config(w).relative == '' and vim.bo[b].buftype == ''
end

-- Never open cards inside Trouble/qf/terminal/float windows: prefer the current
-- window, then one already showing the card's buffer, then the previous window.
local function target_win(bufnr)
  local cur = vim.api.nvim_get_current_win()
  if is_code_win(cur) then
    return cur
  end
  local wins = vim.api.nvim_tabpage_list_wins(0)
  for _, w in ipairs(wins) do
    if is_code_win(w) and vim.api.nvim_win_get_buf(w) == bufnr then
      return w
    end
  end
  local prev = vim.fn.win_getid(vim.fn.winnr '#')
  if prev ~= 0 and is_code_win(prev) then
    return prev
  end
  for _, w in ipairs(wins) do
    if is_code_win(w) then
      return w
    end
  end
  return cur
end

local function goto_card(i)
  local card = state.cards[i]
  local row = card and range(card)
  if not row then
    return notify(string.format('card %d is no longer available', i), vim.log.levels.WARN)
  end
  if state.win and vim.api.nvim_get_current_win() == state.win then
    close_float()
  end
  state.idx = i
  local win = target_win(card.bufnr)
  vim.api.nvim_set_current_win(win)
  if vim.api.nvim_win_get_buf(win) ~= card.bufnr then
    vim.bo[card.bufnr].buflisted = true
    vim.cmd.buffer(card.bufnr)
  end
  vim.api.nvim_win_set_cursor(win, { row + 1, 0 })
  vim.cmd 'normal! ^zvzz'
  refresh_markers()
  render(i)
end

local function to_lines(body)
  local out = {}
  for _, chunk in ipairs(type(body) == 'table' and body or { body or '' }) do
    vim.list_extend(out, vim.split(tostring(chunk), '\n', { plain = true }))
  end
  return out
end

--- Load a deck from a JSON file path (or an already-decoded table) and jump to card 1.
function M.load(src)
  local deck = src
  if type(src) == 'string' then
    local ok, lines = pcall(vim.fn.readfile, src)
    if not ok then
      return notify('cannot read ' .. src, vim.log.levels.ERROR)
    end
    ok, deck = pcall(vim.json.decode, table.concat(lines, '\n'), { luanil = { object = true, array = true } })
    if not ok then
      return notify('invalid JSON in ' .. src .. ': ' .. tostring(deck), vim.log.levels.ERROR)
    end
  end
  if type(deck) ~= 'table' or type(deck.cards) ~= 'table' or #deck.cards == 0 then
    return notify('deck has no cards', vim.log.levels.ERROR)
  end

  M.clear()
  state.title = deck.title
  local skipped = 0
  for _, c in ipairs(deck.cards) do
    local path = type(c.file) == 'string' and vim.fn.fnamemodify(c.file, ':p')
    local line = tonumber(c.line)
    if path and line and vim.fn.filereadable(path) == 1 then
      local bufnr = vim.fn.bufadd(path)
      vim.fn.bufload(bufnr)
      local n = vim.api.nvim_buf_line_count(bufnr)
      local s = math.min(math.max(math.floor(line), 1), n)
      local e = math.min(math.max(math.floor(tonumber(c.end_line) or s), s), n)
      table.insert(state.cards, {
        bufnr = bufnr,
        mark = vim.api.nvim_buf_set_extmark(bufnr, ns, s - 1, 0, { end_row = e - 1, end_col = 0 }),
        kind = KINDS[c.kind] and c.kind or 'why',
        title = type(c.title) == 'string' and c.title or nil,
        body = to_lines(c.body),
      })
    else
      skipped = skipped + 1
    end
  end

  if #state.cards == 0 then
    return notify('no cards could be placed (bad file/line)', vim.log.levels.ERROR)
  end
  goto_card(1)
  notify(
    string.format('%s%d card(s)%s. ]t/[t to step, <leader>ak to open/enter a card, <leader>ax to remove', state.title and (state.title .. ': ') or '', #state.cards, skipped > 0 and string.format(', %d skipped', skipped) or ''),
    skipped > 0 and vim.log.levels.WARN or vim.log.levels.INFO
  )
end

function M.next()
  if #state.cards == 0 then
    return notify 'no cards loaded'
  end
  if state.idx >= #state.cards then
    return notify(string.format('last card (%d/%d)', state.idx, #state.cards))
  end
  goto_card(state.idx + 1)
end

function M.prev()
  if #state.cards == 0 then
    return notify 'no cards loaded'
  end
  if state.idx <= 1 then
    return notify(string.format('first card (1/%d)', #state.cards))
  end
  goto_card(state.idx - 1)
end

--- Like LSP hover: if a card is open, jump into it; otherwise re-open the card under
--- the cursor (narrowest range wins), else the last active one.
function M.open()
  if #state.cards == 0 then
    return notify 'no cards loaded'
  end
  if state.win and vim.api.nvim_win_is_valid(state.win) then
    if vim.api.nvim_get_current_win() ~= state.win then
      vim.api.nvim_set_current_win(state.win)
    end
    return
  end
  local buf = vim.api.nvim_get_current_buf()
  local r = vim.api.nvim_win_get_cursor(0)[1] - 1
  local best, best_size
  for i, card in ipairs(state.cards) do
    local s, e = nil, nil
    if card.bufnr == buf then
      s, e = range(card)
    end
    if s and r >= s and r <= e and (not best_size or e - s < best_size or (e - s == best_size and i == state.idx)) then
      best, best_size = i, e - s
    end
  end
  if best then
    state.idx = best
    refresh_markers()
    render(best)
  else
    goto_card(math.max(state.idx, 1))
  end
end

--- Delete the whole deck. Returns card count.
function M.clear()
  local n = #state.cards
  close_float()
  for _, card in ipairs(state.cards) do
    if vim.api.nvim_buf_is_valid(card.bufnr) then
      vim.api.nvim_buf_clear_namespace(card.bufnr, ns, 0, -1)
    end
  end
  state = { title = nil, cards = {}, idx = 0, win = nil }
  return n
end

return M
