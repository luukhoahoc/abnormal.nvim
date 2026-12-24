-- The tab page that holds the workspace: which session is open, its windows and its keys.
local agents = require("abnormal.agents")
local blocks = require("abnormal.blocks")
local changes = require("abnormal.changes")
local chat = require("abnormal.chat")
local layout = require("abnormal.layout")
local rows = require("abnormal.rows")
local sidebar = require("abnormal.sidebar")
local store = require("abnormal.store")
local syntax = require("abnormal.syntax")
local theme = require("abnormal.theme")

local api = vim.api
local M = {}

local prompt_namespace = api.nvim_create_namespace("abnormal_prompt")
local draw_delay = 30
local spinner_delay = 120

local tab, current, saved_options
local chats = {}
local panel_buffers = {}
local session_at_line = {}
local draw_queued = false
local shown_counts
local spinner_timer

local backgrounds = { sessions = "AbSide", chat = "Normal", prompt = "AbRaised", changes = "AbSide" }

local function is_visible()
  return tab ~= nil and api.nvim_tabpage_is_valid(tab) and api.nvim_get_current_tabpage() == tab
end

local function find_window(panel)
  if not tab or not api.nvim_tabpage_is_valid(tab) then
    return nil
  end
  for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
    if vim.w[win].abnormal_panel == panel then
      return win
    end
  end
end

local function focus(panel)
  local win = find_window(panel)
  if win then
    api.nvim_set_current_win(win)
  end
  return win
end

-- Drawing -------------------------------------------------------------------

local function escape(text)
  return (text:gsub("%%", "%%%%"))
end

local function thousands(count)
  if count >= 1000000 then
    return ("%.3gM"):format(count / 1000000)
  end
  return count >= 1000 and math.floor(count / 1000 + 0.5) .. "k" or tostring(count)
end

local function titled(left, title, right, width)
  local room = width - vim.fn.strdisplaywidth(left .. right) - 5
  return (" %s%s%%=%s "):format(left, escape(blocks.shorten(title, room)), escape(right))
end

local function bar_text(panel, width)
  if not current then
    return " " .. panel
  elseif panel == "chat" then
    return titled(sidebar.icon(current) .. " ", current.title, current.agent .. "  " .. sidebar.place(current), width)
  elseif panel == "prompt" then
    local rule = current.permission == "ask" and "asks first" or "own rules"
    local usage = current.usage and current.usage.size and "  " .. thousands(current.usage.used or 0) .. " / " .. thousands(current.usage.size) or ""
    return titled("To ", current.title, current.agent .. "  " .. rule .. usage, width)
  elseif panel == "changes" then
    return titled("", "Changes", current.branch or "", width)
  end
  return " Sessions"
end

local function draw_bars()
  for _, win in ipairs(api.nvim_tabpage_list_wins(tab)) do
    local panel = vim.w[win].abnormal_panel
    if panel then
      local text = bar_text(panel, api.nvim_win_get_width(win))
      if vim.wo[win].winbar ~= text then
        api.nvim_set_option_value("winbar", text, { scope = "local", win = win })
      end
    end
  end
end

local function is_empty(buf)
  return api.nvim_buf_line_count(buf) == 1 and api.nvim_buf_get_lines(buf, 0, 1, false)[1] == ""
end

local function draw_prompt_hint(buf)
  api.nvim_buf_clear_namespace(buf, prompt_namespace, 0, -1)
  if is_empty(buf) then
    api.nvim_buf_set_extmark(buf, prompt_namespace, 0, 0, { virt_text = { { "Message " .. current.agent, "AbDim" } }, virt_text_pos = "overlay" })
  end
end

local function draw()
  if not is_visible() then
    return
  end
  local sessions_win = find_window("sessions")
  if sessions_win then
    session_at_line = sidebar.draw(panel_buffers.sessions, current, api.nvim_win_get_width(sessions_win))
  end
  if current and find_window("chat") then
    chats[current.id]:flush()
  end
  draw_bars()
  local counts = store.count("waiting") .. "/" .. store.count("working")
  if counts ~= shown_counts then
    shown_counts = counts
    vim.cmd.redrawstatus()
  end
end

local function queue_draw()
  if not draw_queued and is_visible() then
    draw_queued = true
    vim.defer_fn(function()
      draw_queued = false
      draw()
    end, draw_delay)
  end
end

local function update_spinner()
  local busy = current and is_visible() and (current.state == "working" or current.state == "starting")
  if busy and not spinner_timer then
    spinner_timer = vim.uv.new_timer()
    spinner_timer:start(spinner_delay, spinner_delay, vim.schedule_wrap(function()
      if spinner_timer and find_window("chat") then
        chats[current.id]:draw_tail()
      end
    end))
  elseif not busy and spinner_timer then
    spinner_timer:close()
    spinner_timer = nil
  end
end

local function refresh_changes()
  if current and find_window("changes") then
    changes.refresh(panel_buffers.changes, current)
  end
end

store.subscribe(function(session, index)
  if not chats[session.id] then
    chats[session.id] = chat.new(session)
    M.set_chat_keys(session)
  end
  local block = index and session.blocks[index]
  if #session.blocks > 0 then
    chats[session.id]:mark(index or #session.blocks)
  end
  local prompt_win = session == current and is_visible() and find_window("prompt")
  if prompt_win and api.nvim_win_get_buf(prompt_win) ~= (agents.prompt_buffer(session) or panel_buffers.no_prompt) then
    M.show_prompt(prompt_win)
  end
  local tool_ended = block and block.kind == "tool" and block.status ~= "pending" and block.status ~= "in_progress"
  if session == current and (tool_ended or not index and session.state == "done") then
    refresh_changes()
  end
  update_spinner()
  queue_draw()
end)

syntax.on_load(function()
  for _, shown in pairs(chats) do
    shown:mark_uncoloured()
  end
  refresh_changes()
  queue_draw()
end)

-- Windows -------------------------------------------------------------------

local function set_window(win, buf, panel)
  api.nvim_win_set_buf(win, buf)
  vim.w[win].abnormal_panel = panel
  local background = backgrounds[panel]
  local options = {
    winhighlight = ("Normal:%s,EndOfBuffer:%s,LineNr:%s,CursorLineNr:%s,CursorLine:AbSelected,WinBar:AbBar,WinBarNC:AbBarNC,WinSeparator:AbSeparator"):format(background, background, background, background),
    statusline = "%!v:lua.require'abnormal.statusline'.render()",
    fillchars = "vert: ,horiz: ,horizup: ,horizdown: ,vertleft: ,vertright: ,verthoriz: ,eob: ",
    number = false,
    relativenumber = false,
    signcolumn = "no",
    foldcolumn = "0",
    foldenable = false,
    colorcolumn = "",
    cursorline = false,
    list = false,
    spell = false,
    wrap = true,
    linebreak = true,
    breakindent = true,
    conceallevel = 2,
    concealcursor = "nc",
    statuscolumn = panel == "prompt" and "  " or "",
    winfixwidth = panel == "sessions",
    winfixheight = panel == "prompt",
  }
  for name, value in pairs(options) do
    api.nvim_set_option_value(name, value, { scope = "local", win = win })
  end
end

-- Paths, file completion and shell commands in these windows then belong to the worktree of the session.
local function use_session_folder(win)
  api.nvim_win_call(win, function()
    vim.cmd.lcd(vim.fn.fnameescape(current.cwd))
  end)
end

function M.show_prompt(win)
  local buf = agents.prompt_buffer(current) or panel_buffers.no_prompt
  set_window(win, buf, "prompt")
  use_session_folder(win)
  if buf ~= panel_buffers.no_prompt then
    M.set_prompt_keys(buf)
    draw_prompt_hint(buf)
  end
end

local function show_session_buffers()
  local chat_win, prompt_win = find_window("chat"), find_window("prompt")
  if chat_win then
    local shown = chats[current.id]
    set_window(chat_win, shown.buf, "chat")
    shown:resize(api.nvim_win_get_width(chat_win))
    shown:flush()
    shown:enter(chat_win)
    use_session_folder(chat_win)
  end
  if prompt_win then
    M.show_prompt(prompt_win)
  end
end

function M.open_session(session)
  local chat_win = find_window("chat")
  if current and chat_win and api.nvim_win_get_buf(chat_win) == chats[current.id].buf then
    chats[current.id]:leave(chat_win)
  end
  current = session
  show_session_buffers()
  refresh_changes()
  update_spinner()
  draw()
end

local function arrange()
  api.nvim_set_current_tabpage(tab)
  local chat_win = find_window("chat")
  if chat_win and current then
    chats[current.id]:leave(chat_win)
  end
  local panel = vim.w.abnormal_panel
  vim.cmd("silent! only")
  layout.build(layout.cockpit, api.nvim_get_current_win(), function(win, name)
    set_window(win, panel_buffers[name] or panel_buffers.no_prompt, name)
  end)
  if current then
    show_session_buffers()
  end
  refresh_changes()
  draw()
  if not (panel and focus(panel)) then
    focus("prompt")
  end
end

-- These options have no per-window value, so they change only while the workspace tab is in front.
local tab_options = { laststatus = 3, showmode = false, showtabline = 0, equalalways = false, pumheight = 10 }

local function apply_tab_options()
  if saved_options then
    return
  end
  saved_options = {}
  for name, value in pairs(tab_options) do
    saved_options[name] = vim.o[name]
    vim.o[name] = value
  end
end

local function restore_tab_options()
  for name, value in pairs(saved_options or {}) do
    vim.o[name] = value
  end
  saved_options = nil
end

local function set_autocommands()
  local group = api.nvim_create_augroup("abnormal", { clear = true })
  api.nvim_create_autocmd("TabLeave", {
    group = group,
    callback = function()
      if is_visible() then
        restore_tab_options()
      end
    end,
  })
  api.nvim_create_autocmd("TabEnter", {
    group = group,
    callback = function()
      if is_visible() then
        apply_tab_options()
        draw()
      end
      update_spinner()
    end,
  })
  api.nvim_create_autocmd("ColorScheme", { group = group, callback = theme.apply })
  api.nvim_create_autocmd("ModeChanged", {
    group = group,
    callback = function()
      -- Redrawing while the completion menu opens would move the cursor back by one character.
      local completing = vim.v.event.new_mode:find("^ic") or vim.v.event.old_mode:find("^ic")
      if is_visible() and not completing then
        vim.cmd.redrawstatus()
      end
    end,
  })
  api.nvim_create_autocmd("WinResized", {
    group = group,
    callback = function()
      local win = current and is_visible() and find_window("chat")
      if win then
        chats[current.id]:resize(api.nvim_win_get_width(win))
        queue_draw()
      end
    end,
  })
  api.nvim_create_autocmd("VimResized", {
    group = group,
    callback = function()
      if is_visible() then
        arrange()
      end
    end,
  })
end

-- Actions -------------------------------------------------------------------

local function send_prompt()
  local buf = api.nvim_get_current_buf()
  local session = current
  local text = vim.trim(table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n"))
  if text == "" then
    return
  end
  if text == "/new" then
    api.nvim_buf_set_lines(buf, 0, -1, false, {})
    M.new_session({ cwd = session.cwd })
  elseif agents.send(session, text) then
    -- Sending to a stopped agent gives the session a new prompt buffer.
    buf = agents.prompt_buffer(session)
    api.nvim_buf_set_lines(buf, 0, -1, false, {})
    chats[session.id].at_end = true
    local chat_win = find_window("chat")
    if chat_win then
      chats[session.id]:enter(chat_win)
    end
    draw_prompt_hint(buf)
  end
end

local function write_prompt()
  if focus("prompt") then
    vim.cmd("startinsert!")
  end
end

local function answer(block, key)
  for _, choice in ipairs(block and blocks.choices(block.ask) or {}) do
    if choice.key == key then
      agents.answer(current, block, choice.option)
      return
    end
  end
end

local function toggle_details()
  local block, index = chats[current.id]:block_at(api.nvim_win_get_cursor(0)[1])
  if block and (block.kind == "tool" or block.kind == "thought") then
    block.expanded = not block.expanded
    chats[current.id].dirty[index] = true
    draw()
  end
end

local function stop_agent()
  agents.stop(current)
end

function M.set_chat_keys(session)
  local function map(key, action, description)
    vim.keymap.set("n", key, action, { buffer = chats[session.id].buf, nowait = true, desc = description })
  end
  for key = 1, 9 do
    map(tostring(key), function()
      answer(chats[session.id]:ask_at(api.nvim_win_get_cursor(0)[1]), key)
    end, "Answer the agent")
  end
  map("i", write_prompt, "Write a prompt")
  map("<CR>", toggle_details, "Show or hide details")
  map("<C-c>", stop_agent, "Stop the agent")
  map("]]", function()
    vim.fn.search("^  ❯", "W")
  end, "Next turn")
  map("[[", function()
    vim.fn.search("^  ❯", "bW")
  end, "Previous turn")
end

function M.send_from_insert()
  vim.cmd.stopinsert()
  send_prompt()
end

-- True when the selected item of the completion menu would change the text before the cursor.
local function completes_more()
  if vim.fn.pumvisible() == 0 then
    return false
  end
  local info = vim.fn.complete_info({ "selected", "items" })
  local item = info.items[info.selected + 1]
  local before = api.nvim_get_current_line():sub(1, api.nvim_win_get_cursor(0)[2])
  return item ~= nil and not vim.endswith(before, item.word)
end

function M.set_prompt_keys(buf)
  if vim.b[buf].abnormal_prompt then
    return
  end
  vim.b[buf].abnormal_prompt = true
  -- agentic.nvim maps keys that open and close its own windows, which this workspace does not use.
  for _, mode in ipairs({ "n", "i", "x" }) do
    for _, map in ipairs(api.nvim_buf_get_keymap(buf, mode)) do
      if vim.startswith(map.desc or "", "Agentic:") and not map.desc:find("Paste image", 1, true) then
        pcall(vim.keymap.del, mode, map.lhs, { buffer = buf })
      end
    end
  end
  for key = 1, 9 do
    -- With text in the prompt a number is still a count.
    vim.keymap.set("n", tostring(key), function()
      local request = store.pending(current)[1]
      if not request or not is_empty(buf) then
        return tostring(key)
      end
      vim.schedule(function()
        answer(request, key)
      end)
      return ""
    end, { buffer = buf, expr = true, nowait = true, desc = "Answer the agent" })
  end
  vim.keymap.set("n", "<CR>", send_prompt, { buffer = buf, desc = "Send the prompt" })
  vim.keymap.set("i", "<C-s>", M.send_from_insert, { buffer = buf, desc = "Send the prompt" })
  vim.keymap.set("i", "<CR>", function()
    if completes_more() then
      return "<C-y>"
    end
    -- <C-y> closes the menu and keeps the chosen text. <C-e> would bring back what was typed.
    local close_menu = vim.fn.pumvisible() == 1 and "<C-y>" or ""
    return close_menu .. "<Cmd>lua require('abnormal.workspace').send_from_insert()<CR>"
  end, { buffer = buf, expr = true, desc = "Accept the completion, or send the prompt" })
  for _, key in ipairs({ "<C-j>", "<S-CR>", "<M-CR>" }) do
    vim.keymap.set("i", key, "<CR>", { buffer = buf, desc = "New line" })
  end
  -- Without "popup", which draws a second window with the same text next to the menu.
  vim.bo[buf].completeopt = "menu,menuone,noinsert,fuzzy"
  -- Completion plugins would open a second menu over this one.
  vim.b[buf].completion = false
  vim.keymap.set("n", "<C-c>", stop_agent, { buffer = buf, desc = "Stop the agent" })
  api.nvim_create_autocmd({ "TextChanged", "TextChangedI" }, {
    buffer = buf,
    callback = function()
      draw_prompt_hint(buf)
    end,
  })
end

local function set_panel_keys()
  local buf = panel_buffers.sessions
  vim.keymap.set("n", "<CR>", function()
    local session = session_at_line[api.nvim_win_get_cursor(0)[1]]
    if session then
      M.open_session(session)
      focus("chat")
    end
  end, { buffer = buf, desc = "Open the session" })
  vim.keymap.set("n", "n", function()
    M.new_session({ cwd = current and current.cwd })
  end, { buffer = buf, nowait = true, desc = "New session in this folder" })
  for key, panel in pairs({ s = "sessions", c = "chat", p = "prompt", d = "changes" }) do
    vim.keymap.set("n", "<leader>j" .. key, function()
      if is_visible() then
        focus(panel)
      end
    end, { desc = "Go to " .. panel })
  end
end

-- options: cwd, agent, permission.
function M.new_session(options)
  M.open()
  local session = agents.start(options)
  if session then
    M.open_session(session)
    write_prompt()
  end
end

function M.open()
  if tab and api.nvim_tabpage_is_valid(tab) then
    api.nvim_set_current_tabpage(tab)
    return
  end
  theme.apply()
  if not panel_buffers.sessions then
    panel_buffers.sessions = rows.new_buffer("abnormal-sessions")
    panel_buffers.changes = rows.new_buffer("abnormal-changes")
    panel_buffers.no_prompt = rows.new_buffer("abnormal-prompt")
    set_panel_keys()
  end
  vim.cmd("tab split")
  tab = api.nvim_get_current_tabpage()
  set_autocommands()
  apply_tab_options()
  arrange()
end

function M.toggle()
  if is_visible() then
    restore_tab_options()
    vim.cmd.tabclose()
    tab = nil
    update_spinner()
    return
  end
  if #store.sessions == 0 then
    M.new_session({})
  else
    M.open()
  end
end

return M
