-- Everything the user can do, declared once. The keys, the palette, the key list, the hints in the
-- statusline and the arguments of :Abnormal all come from this list.
local api = vim.api
local M = {}

local prefix = "<leader>j"

-- Loaded late, because both of these modules need this one for their keys.
local function lazy(name)
  return setmetatable({}, {
    __index = function(_, key)
      return require(name)[key]
    end,
  })
end
local browser, changes = lazy("abnormal.browser"), lazy("abnormal.changes")
local page_notes = lazy("abnormal.page_notes")
local view, workspace = lazy("abnormal.view"), lazy("abnormal.workspace")

local function call(module, name, ...)
  local arguments = { ... }
  return function()
    module[name](unpack(arguments))
  end
end

local function search(pattern, flags)
  return function()
    vim.fn.search(pattern, flags .. "W")
  end
end

-- These work in every window, after Space j. anywhere: also while the workspace is not in front.
M.global = {
  { id = "palette", key = "j", text = "Go to a session or an action", run = call(workspace, "open_palette"), anywhere = true },
  { id = "next", key = "n", text = "Next session that needs you", run = call(workspace, "next_session"), anywhere = true },
  { id = "leave", key = "o", text = "Open or leave the workspace", run = call(workspace, "toggle"), anywhere = true },
  { id = "session", key = "a", text = "New session in this worktree", run = call(workspace, "new_session_here") },
  { id = "agent", key = "A", text = "New session with another agent", run = call(workspace, "choose_agent") },
  { id = "model", key = "M", text = "Choose the model", run = call(workspace, "choose_model") },
  { id = "permissions", key = "m", text = "Permissions: own rules, asks first, full access", run = call(workspace, "next_permission") },
  { id = "worktree", key = "g", text = "New session on another branch, in its own worktree", run = call(workspace, "choose_branch") },
  { id = "stop", key = "x", text = "Stop the agent", run = call(workspace, "stop_agent") },
  { id = "sessions", key = "s", text = "Sessions panel", run = call(view, "toggle_panel", "sessions") },
  { id = "chat", key = "c", text = "Chat", run = call(view, "go_to", "chat") },
  { id = "prompt", key = "p", text = "Prompt", run = call(view, "go_to", "prompt") },
  { id = "changes", key = "d", text = "Changes panel", run = call(view, "toggle_panel", "changes") },
  { id = "review", key = "r", text = "Review the changes side by side", run = call(workspace, "review") },
  { id = "code", key = "e", text = "Code panel", run = call(view, "toggle_panel", "code") },
  { id = "terminal", key = "t", text = "Terminal panel", run = call(view, "toggle_panel", "terminal") },
  { id = "browser", key = "b", text = "Browser panel", run = call(view, "toggle_panel", "browser") },
  { id = "zoom", key = "z", text = "Zoom this panel, and back", run = call(view, "toggle_zoom") },
  { id = "next-layout", key = "l", text = "Next layout", run = call(view, "next_layout") },
  { id = "save-layout", key = "w", text = "Save this arrangement as layout 7", run = call(view, "save_layout") },
  { id = "detach", key = "q", text = "Leave the terminal, agents go on", run = call(workspace, "detach"), anywhere = true },
  { id = "keys", key = "?", text = "Every key", run = call(workspace, "show_keys"), anywhere = true },
}

local asking, busy = { "waiting" }, { "starting", "working", "waiting" }

-- These work in one panel. hint is the short text for the statusline.
-- With states, the hint is shown only while the open session is in one of them.
-- Entries without run are mapped by the panel itself and stand here for the key list.
M.panels = {
  sessions = {
    { key = "<CR>", text = "Open the session", hint = "open", run = call(workspace, "open_under_cursor") },
    { key = "n", text = "New session in the worktree under the cursor", hint = "new", run = call(workspace, "new_session_under_cursor") },
    { key = "w", text = "New session on another branch of this project", hint = "branch", run = call(workspace, "choose_branch_under_cursor") },
    { key = "s", text = "Group by state or by project", hint = "group", run = call(workspace, "toggle_grouping") },
    { key = "x", text = "Close the session", hint = "close", run = call(workspace, "close_under_cursor") },
    { key = "D", text = "Delete the worktree", hint = "delete worktree", run = call(workspace, "delete_worktree_under_cursor") },
  },
  chat = {
    { key = "i", text = "Write a prompt", hint = "write", run = call(workspace, "write_prompt") },
    { key = "1 2 3", text = "Answer the agent", hint = "answer", states = asking },
    { key = "<CR>", text = "Show or hide the details of a step", hint = "details", run = call(view, "toggle_details") },
    { key = "[[", text = "Previous turn", run = search("^  ❯", "b") },
    { key = "]]", text = "Next turn", hint = "turns", run = search("^  ❯", "") },
    { key = "<C-c>", text = "Stop the agent", run = call(workspace, "stop_agent") },
  },
  prompt = {
    { key = "<CR>", text = "Send the prompt, also in Insert mode", hint = "send", run = call(workspace, "send_prompt") },
    { key = "<C-j>", text = "New line in Insert mode" },
    { key = "1 2 3", text = "Answer the agent when the prompt is empty", hint = "answer", states = asking },
    { key = "<C-c>", text = "Stop the agent", hint = "stop", states = busy, run = call(workspace, "stop_agent") },
  },
  changes = {
    { key = "c", modes = { "n", "x" }, text = "Comment on the line or the selected lines", hint = "comment", run = call(workspace, "comment_on_changes") },
    { key = "<CR>", text = "Open the file at this line", hint = "open file", run = call(workspace, "open_changed_file") },
    { key = "]c", text = "Next change", hint = "next", run = call(changes, "go_to_change", 1) },
    { key = "[c", text = "Previous change", run = call(changes, "go_to_change", -1) },
  },
  browser = {
    { key = "o", text = "Open an address, a local port or a file", hint = "open", run = call(workspace, "open_page") },
    { key = "f", text = "Click an element or type into it", hint = "click or type", run = call(browser, "use_element") },
    { key = "a", text = "Put a note on an element, for the prompt", hint = "note", run = call(workspace, "annotate") },
    { key = "a", modes = { "x" }, text = "Put a note on an area selected with Ctrl-v", run = call(workspace, "annotate_area") },
    { key = "x", text = "Take the notes off the page", run = call(page_notes, "clear") },
    { key = "<CR>", text = "Press Enter on the page", run = call(browser, "press_enter") },
    { key = "J", text = "Scroll the page down", hint = "scroll", run = call(browser, "scroll", "down") },
    { key = "K", text = "Scroll the page up", run = call(browser, "scroll", "up") },
    { key = "r", text = "Load the page again", hint = "reload", run = call(browser, "reload") },
    { key = "H", text = "Previous page", hint = "back", run = call(browser, "back") },
    { key = "L", text = "Next page", run = call(browser, "forward") },
    { key = "y", text = "Copy the command that uses this page", run = call(browser, "copy_command") },
  },
}

M.panel_order = { "sessions", "chat", "prompt", "changes", "browser" }

local function add_layouts()
  for index = 1, 9 do
    table.insert(M.global, { id = "layout-" .. index, key = tostring(index), layout = index, run = call(view, "use_layout", index) })
  end
end
add_layouts()

-- The text of layout keys depends on the config. Returns nil for a number without a layout.
function M.text(action)
  if not action.layout then
    return action.text
  end
  local item = require("abnormal.layout").all()[action.layout]
  return item and "Layout " .. item.name
end

function M.run(id)
  for _, action in ipairs(M.global) do
    if action.id == id then
      if action.anywhere or workspace.is_open() then
        action.run()
      else
        vim.notify("Open the workspace first, with :Abnormal")
      end
      return true
    end
  end
  return false
end

function M.ids()
  return vim.tbl_map(function(action)
    return action.id
  end, M.global)
end

-- What each key runs, by the id of its action.
local mapped_functions = {}

-- The key as the user would press it, or the command when another mapping has that key.
function M.label(action)
  local mapped = vim.fn.maparg(prefix .. action.key, "n", false, true)
  if not mapped.callback or mapped.callback ~= mapped_functions[action.id] then
    return ":Abnormal " .. action.id
  end
  local leader = vim.g.mapleader
  return ((leader == nil and "\\" or leader == " " and "Space " or leader) .. "j" .. action.key)
end

function M.label_of(id)
  for _, action in ipairs(M.global) do
    if action.id == id then
      return M.label(action)
    end
  end
end

-- Keys that the user has already mapped stay theirs. Numbers without a layout get no key, except the one that
-- will be the saved layout. The descriptions are for which-key and :map.
function M.map_global()
  for _, action in ipairs(M.global) do
    local lhs = prefix .. action.key
    local mapped = vim.fn.maparg(lhs, "n", false, true)
    local is_free = vim.tbl_isempty(mapped) or tostring(mapped.rhs):find("Abnormal", 1, true)
    local text = M.text(action) or action.id == "layout-7" and "The layout you save"
    if is_free and text then
      mapped_functions[action.id] = function()
        M.run(action.id)
      end
      vim.keymap.set("n", lhs, mapped_functions[action.id], { desc = text })
    end
  end
end

function M.map_panel(buf, panel)
  for _, action in ipairs(M.panels[panel]) do
    if action.run then
      vim.keymap.set(action.modes or "n", action.key, action.run, { buffer = buf, nowait = true, desc = action.text })
    end
  end
  vim.keymap.set("n", "g?", call(workspace, "show_keys"), { buffer = buf, desc = "Every key" })
end

local double_press = 1000
local last_answer = { key = 0, at = 0 }

-- A number answers only while there is a question, and is a count otherwise.
-- find_request() returns the block to answer.
function M.map_answers(buf, find_request)
  for key = 1, 9 do
    vim.keymap.set("n", tostring(key), function()
      local request = find_request()
      if not request then
        -- Neovim draws nothing while it waits for the rest of a count, so an answer pressed twice
        -- would hide what the agent does next.
        local twice = last_answer.key == key and vim.uv.now() - last_answer.at < double_press
        return twice and "" or tostring(key)
      end
      last_answer = { key = key, at = vim.uv.now() }
      vim.schedule(function()
        workspace.answer(request, key)
      end)
      return ""
    end, { buffer = buf, expr = true, nowait = true, desc = "Answer the agent" })
  end
end

-- Returns a list of { key, text } for the statusline. state is that of the open session, or nil.
function M.hints(panel, state)
  local hints = {}
  for _, action in ipairs(M.panels[panel] or {}) do
    if action.hint and (not action.states or vim.list_contains(action.states, state)) then
      hints[#hints + 1] = { action.key, action.hint }
    end
  end
  return hints
end

return M
