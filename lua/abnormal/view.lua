-- The tab page of the workspace: its windows, what they show and how they are arranged.
local actions = require("abnormal.actions")
local agents = require("abnormal.agents")
local bars = require("abnormal.bars")
local browser = require("abnormal.browser")
local changes = require("abnormal.changes")
local chat = require("abnormal.chat")
local config = require("abnormal.config")
local herdr = require("abnormal.herdr")
local history = require("abnormal.history")
local layout = require("abnormal.layout")
local notify = require("abnormal.notify")
local prompt = require("abnormal.prompt")
local rows = require("abnormal.rows")
local sidebar = require("abnormal.sidebar")
local store = require("abnormal.store")
local syntax = require("abnormal.syntax")
local terminal = require("abnormal.terminal")
local theme = require("abnormal.theme")
local windows = require("abnormal.windows")
local worktree = require("abnormal.worktree")

local api = vim.api
-- current is the open session, the one that the prompt and the side panels belong to.
local M = { current = nil }

local draw_delay = 30
local spinner_delay = 120

local saved_options
local chats = {}
local panel_buffers = {}
local code_buffer
local item_at_line = {}
local draw_queued = false
local shown_status
local spinner_timer

-- wanted is the tree to rebuild from when the screen changes. It also holds panels that do not fit right now.
-- arranged is what the windows looked like when wanted was last in step with them.
local wanted, arranged, arranged_size
local zoomed
local arranging = false

-- Drawing -------------------------------------------------------------------

function M.session_in(win)
  local shown = chats[vim.w[win].abnormal_session]
  return shown and shown.session
end

local function draw_bars()
  for _, win in ipairs(api.nvim_tabpage_list_wins(windows.tab)) do
    local panel = vim.w[win].abnormal_panel
    if panel and panel ~= "code" then
      local session = panel == "chat" and M.session_in(win) or panel ~= "chat" and M.current or nil
      local text = bars.text(panel, session, api.nvim_win_get_width(win)) or ""
      if vim.wo[win].winbar ~= text then
        api.nvim_set_option_value("winbar", text, { scope = "local", win = win })
      end
    end
  end
end

-- The cursor stays on its session when the list changes. Without focus it marks the open session.
local function draw_sessions(win)
  local cursor = api.nvim_win_get_cursor(win)
  local item = item_at_line[cursor[1]]
  local target = M.current
  if win == api.nvim_get_current_win() and item then
    target = item.session
  end
  item_at_line = sidebar.draw(panel_buffers.sessions, M.current, api.nvim_win_get_width(win))
  local now = item_at_line[cursor[1]]
  if not target or now and now.session == target then
    return
  end
  for line = 1, api.nvim_buf_line_count(panel_buffers.sessions) do
    if item_at_line[line] and item_at_line[line].session == target then
      api.nvim_win_set_cursor(win, { line, cursor[2] })
      return
    end
  end
end

function M.draw()
  if not windows.is_visible() then
    return
  end
  local sessions_win = windows.find("sessions")
  if sessions_win then
    draw_sessions(sessions_win)
  end
  for _, win in ipairs(windows.list("chat")) do
    local session = M.session_in(win)
    if session then
      chats[session.id]:flush()
    end
  end
  draw_bars()
  local status = table.concat({ store.count("waiting"), store.count("working"), M.current and M.current.state or "" }, " ")
  if status ~= shown_status then
    shown_status = status
    vim.cmd.redrawstatus()
  end
end

local function queue_draw()
  if not draw_queued and windows.is_visible() then
    draw_queued = true
    vim.defer_fn(function()
      draw_queued = false
      M.draw()
    end, draw_delay)
  end
end

local function busy_chats()
  local busy = {}
  for _, win in ipairs(windows.is_visible() and windows.list("chat") or {}) do
    local session = M.session_in(win)
    if session and (session.state == "working" or session.state == "starting") then
      busy[#busy + 1] = chats[session.id]
    end
  end
  return busy
end

local function update_spinner()
  local busy = #busy_chats() > 0
  if busy and not spinner_timer then
    spinner_timer = vim.uv.new_timer()
    spinner_timer:start(spinner_delay, spinner_delay, vim.schedule_wrap(function()
      for _, shown in ipairs(spinner_timer and busy_chats() or {}) do
        shown:draw_tail()
      end
    end))
  elseif not busy and spinner_timer then
    spinner_timer:close()
    spinner_timer = nil
  end
end

local function refresh_changes()
  if M.current and windows.find("changes") then
    changes.refresh(panel_buffers.changes, M.current)
  elseif not M.current then
    changes.clear(panel_buffers.changes)
  end
end

-- The agent or the user may have created worktrees or switched branches.
function M.refresh_worktrees(root)
  worktree.refresh(root, function(known)
    for _, session in ipairs(store.sessions) do
      for _, place in ipairs(known) do
        if session.worktree == place.path then
          session.branch = place.branch
        end
      end
    end
    queue_draw()
  end)
end

local function set_chat_keys(session)
  local shown = chats[session.id]
  actions.map_panel(shown.buf, "chat")
  actions.map_answers(shown.buf, function()
    return shown:ask_at(api.nvim_win_get_cursor(0)[1])
  end)
end

local function shown_sessions()
  local sessions = {}
  for _, win in ipairs(windows.list("chat")) do
    sessions[#sessions + 1] = M.session_in(win)
  end
  return sessions
end

local function is_on_screen(session)
  return windows.is_visible() and vim.list_contains(shown_sessions(), session)
end

local last_state = {}

local function report_state(session)
  if last_state[session] ~= session.state then
    last_state[session] = session.state
    if notify.state_changed(session, is_on_screen(session)) then
      session.unseen = true
    end
    herdr.update()
  end
end

store.subscribe(function(session, index)
  if not chats[session.id] then
    chats[session.id] = chat.new(session)
    set_chat_keys(session)
  end
  local block = index and session.blocks[index]
  if #session.blocks > 0 then
    chats[session.id]:mark(index or #session.blocks)
  end
  local prompt_win = session == M.current and windows.is_visible() and windows.find("prompt")
  if prompt_win and api.nvim_win_get_buf(prompt_win) ~= (agents.prompt_buffer(session) or panel_buffers.no_prompt) then
    M.show_prompt(prompt_win)
  end
  local tool_ended = block and block.kind == "tool" and block.status ~= "pending" and block.status ~= "in_progress"
  local turn_ended = not index and session.state == "done"
  if session == M.current and (tool_ended or turn_ended) then
    refresh_changes()
  end
  if turn_ended and session.root then
    M.refresh_worktrees(session.root)
  end
  report_state(session)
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

-- Panels --------------------------------------------------------------------

-- Paths, file completion and shell commands in these windows then belong to the worktree of the session.
local function use_session_folder(win, session)
  api.nvim_win_call(win, function()
    vim.cmd.lcd(vim.fn.fnameescape(session and session.cwd or vim.fn.getcwd(-1, -1)))
  end)
end

function M.show_prompt(win)
  local buf = M.current and agents.prompt_buffer(M.current) or panel_buffers.no_prompt
  windows.show(win, buf, "prompt")
  use_session_folder(win, M.current)
  if buf ~= panel_buffers.no_prompt then
    prompt.set_keys(buf, M.current)
    prompt.draw_hint(buf, M.current)
  end
end

local function leave_chat(win)
  local session = M.session_in(win)
  if session and api.nvim_win_get_buf(win) == chats[session.id].buf then
    chats[session.id]:leave(win)
  end
end

local function show_chat(win, session)
  leave_chat(win)
  vim.w[win].abnormal_session = session and session.id
  if not session then
    windows.show(win, panel_buffers.no_chat, "chat")
    use_session_folder(win, nil)
    return
  end
  session.unseen = false
  local shown = chats[session.id]
  windows.show(win, shown.buf, "chat")
  shown:resize(api.nvim_win_get_width(win))
  shown:flush()
  shown:enter(win)
  use_session_folder(win, session)
end

local function show_terminal(win)
  if M.current then
    windows.show(win, terminal.buffer(M.current.cwd), "terminal")
    terminal.start(win, M.current.cwd)
  else
    windows.show(win, panel_buffers.blank, "terminal")
  end
end

local function show_code(win)
  if not (code_buffer and api.nvim_buf_is_valid(code_buffer)) then
    code_buffer = api.nvim_create_buf(true, false)
  end
  windows.show_code(win, code_buffer)
end

-- Everything that follows the open session, except the chat windows.
local function show_session_panels()
  local prompt_win, terminal_win, code_win = windows.find("prompt"), windows.find("terminal"), windows.find("code")
  if prompt_win then
    M.show_prompt(prompt_win)
  end
  if terminal_win then
    show_terminal(terminal_win)
  end
  if code_win then
    use_session_folder(code_win, M.current)
  end
  refresh_changes()
  update_spinner()
  M.draw()
end

local function place(win, panel, min)
  vim.w[win].abnormal_min = min
  -- A window that is split off another one starts with a copy of its options, but not of its variables.
  if panel == "code" then
    show_code(win)
  elseif panel == "chat" then
    show_chat(win, nil)
  elseif panel == "prompt" then
    M.show_prompt(win)
  elseif panel == "terminal" then
    show_terminal(win)
  else
    windows.show(win, panel_buffers[panel], panel)
  end
  if panel == "browser" then
    -- The window gets its size later.
    vim.schedule(browser.show)
  end
end

-- Fills the chat windows. previous are the sessions that were on screen before.
local function show_chats(previous)
  local wins = windows.list("chat")
  local picked = previous
  if #previous ~= #wins or not vim.list_contains(previous, M.current) then
    picked = vim.list_slice(store.opened(), 1, #wins)
    if #wins > 0 and M.current and not vim.list_contains(picked, M.current) then
      picked[#wins] = M.current
    end
  end
  for index, win in ipairs(wins) do
    show_chat(win, picked[index])
  end
end

local function current_chat()
  for _, win in ipairs(windows.list("chat")) do
    if M.session_in(win) == M.current then
      return win
    end
  end
  return windows.find("chat")
end

function M.focus_chat()
  local win = current_chat()
  if win then
    api.nvim_set_current_win(win)
  end
  return win
end

local function empty_chat()
  for _, win in ipairs(windows.list("chat")) do
    if not M.session_in(win) then
      return win
    end
  end
end

function M.open_session(session)
  local on_screen = vim.list_contains(shown_sessions(), session)
  local win = not on_screen and (empty_chat() or current_chat())
  M.current = session
  if win then
    show_chat(win, session)
  end
  show_session_panels()
end

-- Layouts -------------------------------------------------------------------

-- Call when the windows match what the user asked for.
local function mark_arranged()
  arranged = layout.capture()
  arranged_size = { vim.o.columns, vim.o.lines }
end

local function has_size(size)
  return size ~= nil and size[1] == vim.o.columns and size[2] == vim.o.lines
end

-- Learns from windows that the user moved, resized, opened or closed.
local function remember()
  if not windows.is_visible() or zoomed or not has_size(arranged_size) then
    return
  end
  local tree = layout.capture()
  if not tree or vim.deep_equal(tree, arranged) then
    return
  end
  arranged = tree
  -- On a narrow screen the windows are only a part of what the user wants.
  if not layout.hides_panels(wanted) then
    wanted = tree
  end
end

local function remember_code()
  local win = windows.find("code")
  if win then
    code_buffer = api.nvim_win_get_buf(win)
  end
end

-- Replaces every window of the tab page with the tree.
local function arrange(tree)
  local panel = vim.w.abnormal_panel
  local previous = shown_sessions()
  remember_code()
  for _, win in ipairs(windows.list("chat")) do
    leave_chat(win)
    vim.w[win].abnormal_session = nil
  end
  zoomed = nil
  arranging = true
  vim.cmd("silent! only")
  layout.build(tree, api.nvim_get_current_win(), place)
  arranging = false
  show_chats(previous)
  show_session_panels()
  mark_arranged()
  if not (panel == "chat" and M.focus_chat() or panel and windows.focus(panel) or windows.focus("prompt")) then
    M.focus_chat()
  end
end

function M.use_layout(index)
  local chosen = layout.all()[index]
  if not chosen then
    vim.notify(index == 7 and "No saved layout yet. Arrange the panels, then press " .. actions.label_of("save-layout") or "There is no layout " .. index)
    return
  end
  layout.current = chosen.name
  wanted = vim.deepcopy(chosen.tree)
  arrange(wanted)
  vim.cmd.redrawstatus()
end

function M.next_layout()
  M.use_layout(layout.next_index())
end

local function unzoom()
  if zoomed then
    arrange(zoomed)
  end
end

function M.toggle_zoom()
  if zoomed then
    unzoom()
    return
  end
  remember()
  local tree = layout.hides_panels(wanted) and layout.capture() or wanted
  if #api.nvim_tabpage_list_wins(0) > 1 then
    remember_code()
    zoomed = tree
    vim.cmd("silent! only")
    M.draw()
  end
end

function M.save_layout()
  unzoom()
  local tree = layout.capture()
  if layout.save(tree) then
    wanted = tree
    vim.notify("Layout saved. " .. actions.label_of("layout-7") .. " opens it")
    vim.cmd.redrawstatus()
  end
end

-- Neovim shares the room of a window that opens or closes among all others, also those with a fixed size.
-- Returns a function that gives the sessions and the prompt their size back.
local function keep_sizes()
  local sessions_win, prompt_win = windows.find("sessions"), windows.find("prompt")
  local width = sessions_win and api.nvim_win_get_width(sessions_win)
  local height = prompt_win and api.nvim_win_get_height(prompt_win)
  return function()
    -- Making the lowest window smaller can enlarge the command line instead.
    local cmdheight = vim.o.cmdheight
    if width and api.nvim_win_is_valid(sessions_win) then
      api.nvim_win_set_width(sessions_win, width)
    end
    if height and api.nvim_win_is_valid(prompt_win) then
      api.nvim_win_set_height(prompt_win, height)
    end
    if vim.o.cmdheight ~= cmdheight then
      vim.o.cmdheight = cmdheight
    end
  end
end

local places = {
  sessions = { split = "left", size = 34, min = 120 },
  chat = { split = "right", size = 0.4 },
  prompt = { split = "below", size = 5 },
  -- Side by side these two leave no room for the chat, so opening one closes the other.
  changes = { split = "right", size = 0.33, min = 150, replaces = "browser" },
  browser = { split = "right", size = 0.5, min = 100, replaces = "changes" },
  code = { split = "right", size = 0.45, min = 100 },
  terminal = { split = "below", size = 0.3 },
}

local function open_panel(panel)
  local spot = places[panel]
  local side = spot.split ~= "below"
  local total = side and vim.o.columns or vim.o.lines
  local size = spot.size < 1 and math.floor(total * spot.size) or spot.size
  local restore_sizes = keep_sizes()
  local win = api.nvim_open_win(panel_buffers.blank, true, { split = spot.split, win = -1, [side and "width" or "height"] = size })
  local replaced = spot.replaces and windows.find(spot.replaces)
  if replaced then
    api.nvim_win_close(replaced, true)
    api.nvim_win_set_width(win, size)
  end
  place(win, panel, spot.min or 0)
  if panel == "chat" then
    show_chat(win, M.current)
  end
  restore_sizes()
  refresh_changes()
  update_spinner()
  M.draw()
  return win
end

-- Moves the cursor to the panel, and opens it first when it is closed.
function M.go_to(panel)
  unzoom()
  return panel == "chat" and M.focus_chat() or windows.focus(panel) or open_panel(panel)
end

function M.toggle_panel(panel)
  if vim.w.abnormal_panel ~= panel or zoomed then
    M.go_to(panel)
    if panel == "terminal" and vim.bo.buftype == "terminal" then
      vim.cmd.startinsert()
    end
  elseif vim.fn.winlayout()[1] ~= "leaf" then
    remember_code()
    api.nvim_win_close(0, true)
    if not windows.focus("prompt") then
      M.focus_chat()
    end
    M.draw()
  end
end

function M.open_file(path, line)
  local win = M.go_to("code")
  code_buffer = vim.fn.bufadd(path)
  vim.bo[code_buffer].buflisted = true
  show_code(win)
  use_session_folder(win, M.current)
  if line then
    api.nvim_win_set_cursor(win, { math.min(line, api.nvim_buf_line_count(code_buffer)), 0 })
    vim.cmd("normal! zz")
  end
  M.draw()
end

-- These options have no per-window value, so they change only while the workspace tab is in front.
-- 'breakat' keeps file names in one piece, because lines then wrap only at spaces.
local tab_options = { laststatus = 3, showmode = false, showtabline = 0, equalalways = false, pumheight = 10, breakat = " " }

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
  -- Turning 'equalalways' on makes all windows of this tab page equally large.
  local sizes = vim.fn.winrestcmd()
  for name, value in pairs(saved_options or {}) do
    vim.o[name] = value
  end
  vim.cmd(sizes)
  saved_options = nil
end

-- A file opened from any panel, for example with a picker, lands in the code window.
local function move_to_code(win, buf)
  local cursor = api.nvim_win_get_cursor(win)
  local panel = vim.w[win].abnormal_panel
  if panel == "chat" then
    show_chat(win, M.session_in(win))
  elseif panel == "prompt" then
    M.show_prompt(win)
  else
    windows.show(win, vim.w[win].abnormal_buffer, panel)
  end
  code_buffer = buf
  local code_win = windows.find("code")
  if code_win then
    show_code(code_win)
    api.nvim_set_current_win(code_win)
  else
    code_win = M.go_to("code")
  end
  api.nvim_win_set_cursor(code_win, cursor)
  M.draw()
end

local function check_window(win)
  if not api.nvim_win_is_valid(win) then
    return
  end
  local buf = api.nvim_win_get_buf(win)
  local panel = vim.w[win].abnormal_panel
  local is_file = vim.bo[buf].buftype == "" and api.nvim_win_get_config(win).relative == ""
  if panel and panel ~= "code" then
    if is_file and buf ~= vim.w[win].abnormal_buffer and windows.is_visible() then
      move_to_code(win, buf)
    end
  elseif is_file and api.nvim_win_get_tabpage(win) == windows.tab then
    windows.style_code(win)
  elseif is_file and windows.has_our_style(win) then
    windows.reset(win)
  end
end

local function set_autocommands()
  local group = api.nvim_create_augroup("abnormal", { clear = true })
  local function on(events, callback)
    api.nvim_create_autocmd(events, { group = group, callback = callback })
  end
  on("TabLeave", function()
    if windows.is_visible() then
      restore_tab_options()
    end
  end)
  on("TabEnter", function()
    if windows.is_visible() then
      apply_tab_options()
      for _, session in ipairs(shown_sessions()) do
        session.unseen = false
      end
      if has_size(arranged_size) or zoomed then
        M.draw()
      else
        arrange(wanted)
      end
    end
    update_spinner()
  end)
  on("ColorScheme", theme.apply)
  on("TermResponse", function(event)
    theme.use_terminal_background(event.data.sequence)
  end)
  on("ModeChanged", function()
    -- Redrawing while the completion menu opens would move the cursor back by one character.
    local completing = vim.v.event.new_mode:find("^ic") or vim.v.event.old_mode:find("^ic")
    if windows.is_visible() and not completing then
      vim.cmd.redrawstatus()
    end
  end)
  on("WinResized", function()
    if windows.is_visible() then
      for _, win in ipairs(windows.list("chat")) do
        local session = M.session_in(win)
        if session then
          chats[session.id]:resize(api.nvim_win_get_width(win))
        end
      end
      browser.show()
      remember()
      queue_draw()
    end
  end)
  on("WinClosed", function()
    if windows.is_visible() and not arranging and not zoomed then
      vim.schedule(keep_sizes())
    end
  end)
  on("VimResized", function()
    if windows.is_visible() and not zoomed then
      arrange(wanted)
    end
  end)
  -- With several chats on screen, the prompt and the changes follow the chat that has the cursor.
  on("WinEnter", function()
    local session = windows.is_visible() and vim.w.abnormal_panel == "chat" and M.session_in(0)
    if session and session ~= M.current then
      M.current = session
      show_session_panels()
    end
  end)
  on("UIEnter", function()
    theme.ask_terminal()
    vim.schedule(browser.terminal_changed)
  end)
  on("UILeave", browser.terminal_gone)
  -- tmux drops new images while another window is in front. In herdr this is the only sign of a new terminal,
  -- and it can come a moment before herdr passes images on to it.
  on("FocusGained", function()
    browser.redraw()
    vim.defer_fn(browser.redraw, 300)
  end)
  on("VimLeavePre", function()
    herdr.release()
    browser.close()
  end)
  on("BufWinEnter", function()
    local win = api.nvim_get_current_win()
    -- Whoever opened the file may still have to place the cursor.
    vim.schedule(function()
      check_window(win)
    end)
  end)
end

-- The line under the cursor in the sidebar stands for { session, root, path }, or nothing on a heading.
function M.item_under_cursor()
  return item_at_line[api.nvim_win_get_cursor(0)[1]]
end

-- Forgets a session that has left the store.
function M.drop_session(session, neighbour)
  for _, win in ipairs(windows.list("chat")) do
    if M.session_in(win) == session then
      show_chat(win, nil)
    end
  end
  if session == M.current then
    M.current = nil
    if neighbour then
      M.open_session(neighbour)
    else
      show_session_panels()
    end
  end
  -- These buffers go last, because deleting a buffer also closes the windows that show it.
  agents.close(session)
  api.nvim_buf_delete(chats[session.id].buf, { force = true })
  chats[session.id], last_state[session] = nil, nil
  herdr.update()
  update_spinner()
  M.draw()
end

-- Shows what the user just sent.
function M.follow(session)
  chats[session.id].at_end = true
  for _, win in ipairs(windows.list("chat")) do
    if M.session_in(win) == session then
      chats[session.id]:enter(win)
    end
  end
end

function M.toggle_details()
  local session = M.session_in(0)
  if not session then
    return
  end
  local block, index = chats[session.id]:block_at(api.nvim_win_get_cursor(0)[1])
  if block and (block.kind == "tool" or block.kind == "thought") then
    block.expanded = not block.expanded
    chats[session.id]:mark(index)
    M.draw()
  end
end

local function create_buffers()
  panel_buffers.sessions = rows.new_buffer("abnormal-sessions")
  panel_buffers.changes = rows.new_buffer("abnormal-changes")
  panel_buffers.browser = rows.new_buffer("abnormal-browser")
  panel_buffers.blank = rows.new_buffer("abnormal-blank")
  panel_buffers.no_prompt = rows.new_buffer("abnormal-prompt")
  panel_buffers.no_chat = rows.new_buffer("abnormal-chat")
  browser.setup(panel_buffers.browser, queue_draw)
  rows.set(panel_buffers.no_chat, {
    rows.row(""),
    rows.row("  No session here", "AbStrong"),
    rows.row(("  %s starts one in this worktree. %s finds the others."):format(actions.label_of("session"), actions.label_of("palette")), "AbDim"),
  })
end

function M.open()
  if windows.tab and api.nvim_tabpage_is_valid(windows.tab) then
    api.nvim_set_current_tabpage(windows.tab)
    return
  end
  if windows.tab then
    -- The user closed every window by hand, so there is no arrangement worth keeping.
    wanted = nil
  end
  theme.apply()
  if not panel_buffers.sessions then
    actions.map_global()
    create_buffers()
    for _, panel in ipairs({ "sessions", "changes", "browser" }) do
      actions.map_panel(panel_buffers[panel], panel)
    end
    notify.watch_focus()
    history.restore()
    local roots = {}
    for _, session in ipairs(store.sessions) do
      if session.root and not roots[session.root] then
        roots[session.root] = true
        M.refresh_worktrees(session.root)
      end
    end
    layout.current = layout.find(config.options.layout) and config.options.layout or "Cockpit"
  end
  if vim.bo.buftype == "" then
    code_buffer = api.nvim_get_current_buf()
  end
  vim.cmd("tab split")
  windows.tab = api.nvim_get_current_tabpage()
  set_autocommands()
  theme.ask_terminal()
  apply_tab_options()
  wanted = wanted or vim.deepcopy(layout.all()[layout.find(layout.current)].tree)
  arrange(wanted)
end

function M.leave()
  remember()
  remember_code()
  if #api.nvim_list_tabpages() == 1 then
    vim.cmd("tabnew")
    vim.cmd("tabprevious")
  end
  restore_tab_options()
  vim.cmd.tabclose()
  windows.tab = nil
  update_spinner()
end

return M
