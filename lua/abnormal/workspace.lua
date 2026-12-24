-- The tab page that holds the workspace: which session is open, its windows and its keys.
local agents = require("abnormal.agents")
local bars = require("abnormal.bars")
local blocks = require("abnormal.blocks")
local changes = require("abnormal.changes")
local chat = require("abnormal.chat")
local config = require("abnormal.config")
local layout = require("abnormal.layout")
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
local M = {}

local draw_delay = 30
local spinner_delay = 120

local current, saved_options
local chats = {}
local panel_buffers = {}
local code_buffer
local item_at_line = {}
local draw_queued = false
local shown_counts
local spinner_timer

-- wanted is the tree to rebuild from when the screen changes. It also holds panels that do not fit right now.
-- arranged is what the windows looked like when wanted was last in step with them.
local wanted, arranged, arranged_size
local zoomed
local arranging = false

-- Drawing -------------------------------------------------------------------

local function session_in(win)
  local shown = chats[vim.w[win].abnormal_session]
  return shown and shown.session
end

local function draw_bars()
  for _, win in ipairs(api.nvim_tabpage_list_wins(windows.tab)) do
    local panel = vim.w[win].abnormal_panel
    if panel and panel ~= "code" then
      local session = panel == "chat" and session_in(win) or panel ~= "chat" and current or nil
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
  local target = current
  if win == api.nvim_get_current_win() and item then
    target = item.session
  end
  item_at_line = sidebar.draw(panel_buffers.sessions, current, api.nvim_win_get_width(win))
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

local function draw()
  if not windows.is_visible() then
    return
  end
  local sessions_win = windows.find("sessions")
  if sessions_win then
    draw_sessions(sessions_win)
  end
  for _, win in ipairs(windows.list("chat")) do
    local session = session_in(win)
    if session then
      chats[session.id]:flush()
    end
  end
  draw_bars()
  local counts = store.count("waiting") .. "/" .. store.count("working")
  if counts ~= shown_counts then
    shown_counts = counts
    vim.cmd.redrawstatus()
  end
end

local function queue_draw()
  if not draw_queued and windows.is_visible() then
    draw_queued = true
    vim.defer_fn(function()
      draw_queued = false
      draw()
    end, draw_delay)
  end
end

local function busy_chats()
  local busy = {}
  for _, win in ipairs(windows.is_visible() and windows.list("chat") or {}) do
    local session = session_in(win)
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
  if current and windows.find("changes") then
    changes.refresh(panel_buffers.changes, current)
  elseif not current then
    changes.clear(panel_buffers.changes)
  end
end

-- The agent or the user may have created worktrees or switched branches.
local function refresh_worktrees(root)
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

store.subscribe(function(session, index)
  if not chats[session.id] then
    chats[session.id] = chat.new(session)
    M.set_chat_keys(session)
  end
  local block = index and session.blocks[index]
  if #session.blocks > 0 then
    chats[session.id]:mark(index or #session.blocks)
  end
  local prompt_win = session == current and windows.is_visible() and windows.find("prompt")
  if prompt_win and api.nvim_win_get_buf(prompt_win) ~= (agents.prompt_buffer(session) or panel_buffers.no_prompt) then
    M.show_prompt(prompt_win)
  end
  local tool_ended = block and block.kind == "tool" and block.status ~= "pending" and block.status ~= "in_progress"
  local turn_ended = not index and session.state == "done"
  if session == current and (tool_ended or turn_ended) then
    refresh_changes()
  end
  if turn_ended and session.root then
    refresh_worktrees(session.root)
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

-- Panels --------------------------------------------------------------------

-- Paths, file completion and shell commands in these windows then belong to the worktree of the session.
local function use_session_folder(win, session)
  api.nvim_win_call(win, function()
    vim.cmd.lcd(vim.fn.fnameescape(session and session.cwd or vim.fn.getcwd(-1, -1)))
  end)
end

function M.show_prompt(win)
  local buf = current and agents.prompt_buffer(current) or panel_buffers.no_prompt
  windows.show(win, buf, "prompt")
  use_session_folder(win, current)
  if buf ~= panel_buffers.no_prompt then
    prompt.set_keys(buf, current, { send = M.send_prompt, stop = M.stop_agent, answer = M.answer })
    prompt.draw_hint(buf, current)
  end
end

local function leave_chat(win)
  local session = session_in(win)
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
  local shown = chats[session.id]
  windows.show(win, shown.buf, "chat")
  shown:resize(api.nvim_win_get_width(win))
  shown:flush()
  shown:enter(win)
  use_session_folder(win, session)
end

local function show_terminal(win)
  if current then
    windows.show(win, terminal.buffer(current.cwd), "terminal")
    terminal.start(win, current.cwd)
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
    use_session_folder(code_win, current)
  end
  refresh_changes()
  update_spinner()
  draw()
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
end

local function shown_sessions()
  local sessions = {}
  for _, win in ipairs(windows.list("chat")) do
    sessions[#sessions + 1] = session_in(win)
  end
  return sessions
end

-- Fills the chat windows. previous are the sessions that were on screen before.
local function show_chats(previous)
  local wins = windows.list("chat")
  local picked = previous
  if #previous ~= #wins or not vim.list_contains(previous, current) then
    picked = vim.list_slice(store.sessions, 1, #wins)
    if #wins > 0 and current and not vim.list_contains(picked, current) then
      picked[#wins] = current
    end
  end
  for index, win in ipairs(wins) do
    show_chat(win, picked[index])
  end
end

local function current_chat()
  for _, win in ipairs(windows.list("chat")) do
    if session_in(win) == current then
      return win
    end
  end
  return windows.find("chat")
end

local function focus_chat()
  local win = current_chat()
  if win then
    api.nvim_set_current_win(win)
  end
  return win
end

local function empty_chat()
  for _, win in ipairs(windows.list("chat")) do
    if not session_in(win) then
      return win
    end
  end
end

function M.open_session(session)
  local on_screen = vim.list_contains(shown_sessions(), session)
  local win = not on_screen and (empty_chat() or current_chat())
  current = session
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
  if not (panel == "chat" and focus_chat() or panel and windows.focus(panel) or windows.focus("prompt")) then
    focus_chat()
  end
end

function M.use_layout(index)
  local chosen = layout.all()[index]
  if not chosen then
    vim.notify(index == 7 and "No saved layout yet. Arrange the panels, then press Space jw" or "There is no layout " .. index)
    return
  end
  layout.current = chosen.name
  wanted = vim.deepcopy(chosen.tree)
  arrange(wanted)
  vim.cmd.redrawstatus()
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
    draw()
  end
end

function M.save_layout()
  unzoom()
  local tree = layout.capture()
  if layout.save(tree) then
    wanted = tree
    vim.notify("Layout saved. Space j7 opens it")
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
    show_chat(win, current)
  end
  restore_sizes()
  refresh_changes()
  update_spinner()
  draw()
  return win
end

-- Moves the cursor to the panel, and opens it first when it is closed.
function M.go_to(panel)
  unzoom()
  return panel == "chat" and focus_chat() or windows.focus(panel) or open_panel(panel)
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
      focus_chat()
    end
    draw()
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

-- A file opened from any panel, for example with a picker, lands in the code window.
local function move_to_code(win, buf)
  local cursor = api.nvim_win_get_cursor(win)
  local panel = vim.w[win].abnormal_panel
  if panel == "chat" then
    show_chat(win, session_in(win))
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
  draw()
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
      if has_size(arranged_size) or zoomed then
        draw()
      else
        arrange(wanted)
      end
    end
    update_spinner()
  end)
  on("ColorScheme", theme.apply)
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
        local session = session_in(win)
        if session then
          chats[session.id]:resize(api.nvim_win_get_width(win))
        end
      end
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
    local session = windows.is_visible() and vim.w.abnormal_panel == "chat" and session_in(0)
    if session and session ~= current then
      current = session
      show_session_panels()
    end
  end)
  on("BufWinEnter", function()
    local win = api.nvim_get_current_win()
    -- Whoever opened the file may still have to place the cursor.
    vim.schedule(function()
      check_window(win)
    end)
  end)
end

-- Actions -------------------------------------------------------------------

function M.send_prompt()
  vim.cmd.stopinsert()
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
    for _, win in ipairs(windows.list("chat")) do
      if session_in(win) == session then
        chats[session.id]:enter(win)
      end
    end
    prompt.draw_hint(buf, session)
  end
end

-- Closes the session here. The agent keeps its own history of the conversation.
local function close_session(session)
  local index = 1
  while store.sessions[index] ~= session do
    index = index + 1
  end
  local neighbour = store.sessions[index + 1] or store.sessions[index - 1]
  store.remove_session(session)
  for _, win in ipairs(windows.list("chat")) do
    if session_in(win) == session then
      show_chat(win, nil)
    end
  end
  if session == current then
    current = nil
    if neighbour then
      M.open_session(neighbour)
    else
      show_session_panels()
    end
  end
  -- These buffers go last, because deleting a buffer also closes the windows that show it.
  agents.close(session)
  api.nvim_buf_delete(chats[session.id].buf, { force = true })
  chats[session.id] = nil
  update_spinner()
  draw()
end

local function is_busy(session)
  return session.state == "working" or session.state == "waiting"
end

local function confirm(question)
  return vim.fn.confirm(question, "&Yes\n&No", 2) == 1
end

function M.close_session(session)
  if not is_busy(session) or confirm(("%s is still working. Stop and close it?"):format(session.title)) then
    close_session(session)
  end
end

-- place: root and path, as in the lines of the sidebar.
function M.new_worktree(place)
  if not place.root then
    vim.notify("This folder is not a git repository, so it cannot have worktrees")
    return
  end
  vim.ui.input({ prompt = "Branch for the new worktree: " }, function(branch)
    branch = vim.trim(branch or "")
    if branch == "" then
      return
    end
    worktree.add(place.root, place.path, branch, function(path, failure)
      if not path then
        vim.notify(failure, vim.log.levels.ERROR)
        return
      end
      M.new_session({ cwd = path })
    end)
  end)
end

local function has_unsaved_files(folder)
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if vim.bo[buf].modified and vim.startswith(api.nvim_buf_get_name(buf), folder .. "/") then
      return true
    end
  end
  return false
end

function M.delete_worktree(place)
  if not place.root or place.path == place.root then
    vim.notify("This is the main folder of the project, so it stays")
    return
  end
  local inside = vim.tbl_filter(function(session)
    return session.worktree == place.path
  end, store.sessions)
  if vim.iter(inside):any(is_busy) then
    vim.notify("An agent is still working in this worktree. Stop it first")
    return
  elseif has_unsaved_files(place.path) then
    vim.notify("This worktree has files with unsaved changes in Neovim")
    return
  elseif not confirm(("Delete %s?\nIts branch stays. Files that git ignores, such as .env, are deleted too."):format(place.path)) then
    return
  end
  worktree.remove(place.root, place.path, function(failure)
    if failure then
      vim.notify("The worktree stays. " .. failure, vim.log.levels.WARN)
      return
    end
    terminal.close(place.path)
    for _, session in ipairs(inside) do
      close_session(session)
    end
    refresh_worktrees(place.root)
    vim.notify("Deleted " .. place.path)
  end)
end

function M.toggle_grouping()
  sidebar.by_project = not sidebar.by_project
  draw()
end

local function write_prompt()
  if M.go_to("prompt") then
    vim.cmd("startinsert!")
  end
end

function M.answer(block, key)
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

function M.stop_agent()
  agents.stop(current)
end

function M.set_chat_keys(session)
  local function map(key, action, description)
    vim.keymap.set("n", key, action, { buffer = chats[session.id].buf, nowait = true, desc = description })
  end
  for key = 1, 9 do
    map(tostring(key), function()
      M.answer(chats[session.id]:ask_at(api.nvim_win_get_cursor(0)[1]), key)
    end, "Answer the agent")
  end
  map("i", write_prompt, "Write a prompt")
  map("<CR>", toggle_details, "Show or hide details")
  map("<C-c>", M.stop_agent, "Stop the agent")
  map("]]", function()
    vim.fn.search("^  ❯", "W")
  end, "Next turn")
  map("[[", function()
    vim.fn.search("^  ❯", "bW")
  end, "Previous turn")
end

local function set_panel_keys()
  local function map(key, action, description)
    vim.keymap.set("n", key, function()
      action(item_at_line[api.nvim_win_get_cursor(0)[1]])
    end, { buffer = panel_buffers.sessions, nowait = true, desc = description })
  end
  -- Lines without an item, such as headings, stand for the open session.
  local function place_of(item)
    return item or current and { root = current.root, path = current.worktree } or {}
  end
  map("<CR>", function(item)
    if item and item.session then
      M.open_session(item.session)
      M.go_to("chat")
    elseif item then
      M.new_session({ cwd = item.path })
    end
  end, "Open the session")
  map("n", function(item)
    M.new_session({ cwd = place_of(item).path })
  end, "New session in this worktree")
  map("w", function(item)
    M.new_worktree(place_of(item))
  end, "New worktree with a session")
  map("s", M.toggle_grouping, "Group by state or by project")
  map("x", function(item)
    if item and item.session then
      M.close_session(item.session)
    end
  end, "Close the session")
  map("D", function(item)
    M.delete_worktree(place_of(item))
  end, "Delete the worktree")
end

local function set_workspace_keys()
  local function map(key, action, description)
    vim.keymap.set("n", "<leader>j" .. key, function()
      if windows.is_visible() then
        action()
      end
    end, { desc = description })
  end
  for key, panel in pairs({ s = "sessions", d = "changes", e = "code", t = "terminal", b = "browser" }) do
    map(key, function()
      M.toggle_panel(panel)
    end, "Open, go to or close " .. panel)
  end
  for key, panel in pairs({ c = "chat", p = "prompt" }) do
    map(key, function()
      M.go_to(panel)
    end, "Go to " .. panel)
  end
  for index = 1, 9 do
    map(tostring(index), function()
      M.use_layout(index)
    end, "Use layout " .. index)
  end
  map("l", function()
    M.use_layout(layout.next_index())
  end, "Next layout")
  map("w", M.save_layout, "Save this layout")
  map("z", M.toggle_zoom, "Zoom this panel, or go back")
end

-- options: cwd, agent, permission.
function M.new_session(options)
  M.open()
  local session = agents.start(options)
  if session then
    if session.root then
      refresh_worktrees(session.root)
    end
    M.open_session(session)
    write_prompt()
  end
end

local function create_buffers()
  panel_buffers.sessions = rows.new_buffer("abnormal-sessions")
  panel_buffers.changes = rows.new_buffer("abnormal-changes")
  panel_buffers.browser = rows.new_buffer("abnormal-browser")
  panel_buffers.blank = rows.new_buffer("abnormal-blank")
  panel_buffers.no_prompt = rows.new_buffer("abnormal-prompt")
  panel_buffers.no_chat = rows.new_buffer("abnormal-chat")
  rows.set(panel_buffers.browser, { rows.row(""), rows.row("  The browser panel is not built yet.", "AbDim") })
  rows.set(panel_buffers.no_chat, { rows.row(""), rows.row("  Room for another session. Start one with :Abnormal new <dir>.", "AbDim") })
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
    create_buffers()
    set_panel_keys()
    set_workspace_keys()
    layout.current = layout.find(config.options.layout) and config.options.layout or "Cockpit"
  end
  if vim.bo.buftype == "" then
    code_buffer = api.nvim_get_current_buf()
  end
  vim.cmd("tab split")
  windows.tab = api.nvim_get_current_tabpage()
  set_autocommands()
  apply_tab_options()
  wanted = wanted or vim.deepcopy(layout.all()[layout.find(layout.current)].tree)
  arrange(wanted)
end

function M.toggle()
  if windows.is_visible() then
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
    return
  end
  if #store.sessions == 0 then
    M.new_session({})
  else
    M.open()
  end
end

return M
