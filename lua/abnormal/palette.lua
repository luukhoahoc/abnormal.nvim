-- Floating windows: a list to pick from, used by the palette with sessions and actions, and the list of keys.
local actions = require("abnormal.actions")
local blocks = require("abnormal.blocks")
local rows = require("abnormal.rows")
local sidebar = require("abnormal.sidebar")
local windows = require("abnormal.windows")

local api = vim.api
local M = {}

local max_rows = 14
local no_top = { "", "", "", " ", " ", " ", " ", " " }

local function float(buf, enter, options)
  local win = api.nvim_open_win(buf, enter, vim.tbl_extend("force", {
    relative = "editor",
    style = "minimal",
    border = "solid",
    col = math.floor((vim.o.columns - options.width) / 2) - 1,
  }, options))
  local highlights = "Normal:AbRaised,FloatBorder:AbRaised,FloatTitle:AbBar,CursorLine:AbSelected"
  api.nvim_set_option_value("winhighlight", highlights, { scope = "local", win = win })
  if windows.is_visible() then
    api.nvim_set_option_value("statusline", windows.statusline, { scope = "local", win = win })
  end
  return win
end

-- open_session(session) and go_to(panel) come from the workspace.
local function collect(open_session, go_to)
  local items = {}
  for _, session in ipairs(sidebar.ordered()) do
    items[#items + 1] = {
      icon = sidebar.icon(session),
      highlight = sidebar.highlight(session),
      text = session.title,
      detail = session.agent .. "  " .. sidebar.place(session),
      run = function()
        open_session(session)
      end,
    }
  end
  for _, action in ipairs(actions.global) do
    local text = actions.text(action)
    if text and action.id ~= "palette" then
      items[#items + 1] = {
        text = text,
        detail = actions.label(action),
        run = function()
          actions.run(action.id)
        end,
      }
    end
  end
  for _, panel in ipairs(actions.panel_order) do
    for _, action in ipairs(actions.panels[panel]) do
      if action.run then
        items[#items + 1] = {
          text = action.text,
          detail = panel .. "  " .. action.key,
          run = function()
            go_to(panel)
            action.run()
          end,
        }
      end
    end
  end
  return items
end

-- Shows items to pick from: { text, detail, run }, with an optional icon, highlight and text to search in.
-- typed(query) may return one more item for what the user has typed. query is what to search for at first.
function M.pick(title, items, typed, query)
  for _, item in ipairs(items) do
    item.search = item.search or item.text .. " " .. item.detail
  end
  local shown = items
  local width = math.min(76, vim.o.columns - 4)
  local top = math.max(0, math.floor((vim.o.lines - max_rows - 6) / 3))
  local input, list = rows.new_buffer("abnormal-palette-input"), rows.new_buffer("abnormal-palette")
  vim.bo[input].modifiable = true
  api.nvim_buf_set_lines(input, 0, -1, false, { query or "" })
  vim.b[input].completion = false
  local list_win = float(list, false, { row = top + 3, width = width, height = max_rows, focusable = false, border = no_top })
  local input_win = float(input, true, { row = top, width = width, height = 1, title = " " .. title .. " " })
  api.nvim_set_option_value("statuscolumn", " ", { scope = "local", win = input_win })
  api.nvim_set_option_value("cursorline", true, { scope = "local", win = list_win })
  api.nvim_set_option_value("wrap", false, { scope = "local", win = list_win })

  local function update()
    local query = vim.trim(api.nvim_buf_get_lines(input, 0, 1, false)[1])
    shown = query == "" and items or vim.fn.matchfuzzy(items, query, { key = "search" })
    local extra = typed and query ~= "" and typed(query)
    if extra then
      shown[#shown + 1] = extra
    end
    local found = vim.tbl_map(function(item)
      local detail = " " .. item.detail .. " "
      local text = blocks.shorten(item.text, width - 4 - vim.fn.strdisplaywidth(detail))
      return { segments = { { " " .. (item.icon or " ") .. " ", item.highlight }, { text } }, right = { { detail, "AbDim" } } }
    end, shown)
    rows.set(list, #found > 0 and found or { rows.row(" Nothing matches.", "AbDim") })
    local height = math.max(1, math.min(#shown, max_rows, vim.o.lines - top - 8))
    api.nvim_win_set_height(list_win, height)
    api.nvim_win_set_cursor(list_win, { 1, 0 })
  end

  local closed = false
  local function close()
    if closed then
      return
    end
    closed = true
    vim.cmd.stopinsert()
    for _, buf in ipairs({ input, list }) do
      -- This also closes the window.
      pcall(api.nvim_buf_delete, buf, { force = true })
    end
  end
  local function choose()
    local item = shown[api.nvim_win_get_cursor(list_win)[1]]
    close()
    if item then
      vim.schedule(item.run)
    end
  end
  local function move(step)
    return function()
      local line = (api.nvim_win_get_cursor(list_win)[1] - 1 + step) % math.max(#shown, 1) + 1
      api.nvim_win_set_cursor(list_win, { math.min(line, api.nvim_buf_line_count(list)), 0 })
    end
  end

  local function map(modes, keys, action)
    for _, key in ipairs(keys) do
      vim.keymap.set(modes, key, action, { buffer = input, nowait = true })
    end
  end
  map({ "i", "n" }, { "<C-n>", "<Down>", "<C-j>" }, move(1))
  map({ "i", "n" }, { "<C-p>", "<Up>", "<C-k>" }, move(-1))
  map({ "i", "n" }, { "<CR>" }, choose)
  map({ "i", "n" }, { "<Esc>", "<C-c>" }, close)
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, { buffer = input, callback = update })
  api.nvim_create_autocmd("WinLeave", {
    buffer = input,
    callback = function()
      vim.schedule(close)
    end,
  })
  update()
  api.nvim_set_current_win(input_win)
  api.nvim_win_set_cursor(input_win, { 1, #(query or "") })
  vim.cmd("startinsert!")
end

function M.open(open_session, go_to)
  M.pick("Go to", collect(open_session, go_to))
end

local function key_row(key, text)
  return { segments = { { "  " .. key, "AbBlue" }, { (" "):rep(math.max(1, 14 - vim.fn.strdisplaywidth(key))) .. text } } }
end

function M.show_keys()
  local shown = { rows.row("") }
  local function title(text)
    shown[#shown + 1] = rows.row("  " .. text, "AbStrong")
  end
  local function add_panel(panel)
    title(panel:sub(1, 1):upper() .. panel:sub(2))
    for _, action in ipairs(actions.panels[panel]) do
      shown[#shown + 1] = key_row(action.key, action.text)
    end
    shown[#shown + 1] = rows.row("")
  end
  -- The panel with the cursor comes first.
  local here = vim.w.abnormal_panel
  if actions.panels[here] then
    add_panel(here)
  end
  title("Everywhere")
  for _, action in ipairs(actions.global) do
    local text = actions.text(action)
    if text then
      shown[#shown + 1] = key_row(actions.label(action), text)
    end
  end
  shown[#shown + 1] = rows.row("")
  for _, panel in ipairs(actions.panel_order) do
    if panel ~= here then
      add_panel(panel)
    end
  end
  title("Windows, as always in Neovim")
  shown[#shown + 1] = key_row("Ctrl-w hjkl", "Go to the panel on that side")
  shown[#shown + 1] = key_row("Ctrl-w HJKL", "Move the panel to that side")
  shown[#shown + 1] = key_row("Ctrl-w <>+-", "Resize the panel")
  shown[#shown + 1] = key_row("Ctrl-w q", "Close the panel")
  shown[#shown + 1] = rows.row("")

  local buf = rows.new_buffer("abnormal-keys")
  vim.bo[buf].bufhidden = "wipe"
  rows.set(buf, shown)
  local height = math.min(#shown, vim.o.lines - 6)
  local win = float(buf, true, {
    row = math.floor((vim.o.lines - height) / 2) - 1,
    width = math.min(70, vim.o.columns - 4),
    height = height,
    title = " Keys   q close ",
  })
  for _, key in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", key, function()
      pcall(api.nvim_win_close, win, true)
    end, { buffer = buf, nowait = true })
  end
  api.nvim_create_autocmd("WinLeave", { buffer = buf, once = true, callback = function()
    vim.schedule(function()
      pcall(api.nvim_win_close, win, true)
    end)
  end })
end

return M
