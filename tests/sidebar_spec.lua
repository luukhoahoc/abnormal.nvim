local t = require("helpers")
local sidebar = require("abnormal.sidebar")
local store = require("abnormal.store")

local api = vim.api
vim.o.columns, vim.o.lines = 200, 50
t.setup()
local main, other = t.repository()
t.git(main, "worktree", "add", "-q", "-b", "empty", main .. "-empty")
vim.fn.chdir(main)
local workspace = require("abnormal.workspace")

local function window(name)
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].abnormal_panel == name then
      return win
    end
  end
end

local function list()
  return t.lines(api.nvim_win_get_buf(window("sessions")))
end

local function has(text)
  return vim.list_contains(vim.tbl_map(vim.trim, list()), text)
end

local function press(keys)
  api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
end

local function put_cursor_on(text)
  api.nvim_set_current_win(window("sessions"))
  api.nvim_win_set_cursor(0, { 1, 0 })
  assert(vim.fn.search(text) > 0, "not in the sidebar: " .. text)
end

local function send(session, text)
  assert(require("abnormal.agents").send(session, text))
end

workspace.toggle()
press("<Esc>")
workspace.new_session({ cwd = other })
press("<Esc>")
workspace.new_session({ cwd = other })
press("<Esc>")
local first, second, third = unpack(store.sessions)
t.wait(function()
  return first.state == "idle" and second.state == "idle" and third.state == "idle" and has("READY")
end, "three sessions open")

-- Every state has its own group and icon.
send(first, "edit notes.txt")
send(second, "say hello")
send(third, "fail")
t.wait(function()
  return has("NEEDS YOU") and has("DONE") and has("FAILED")
end, "each session is in the group of its state")
t.equal(vim.tbl_filter(function(line)
  return line:find("^  [●✓✗]")
end, list()), { "  ● edit notes.txt", "  ✗ fail", "  ✓ say hello" }, "sessions that need the user come first")
assert(has("fake  demo/main") and has("fake  demo/other"))
send(second, "count slow 60")
t.wait(function()
  return has("WORKING")
end, "a running session is listed as working")

-- Enter opens the session on that line, and the cursor stays on a session that moves to another group.
put_cursor_on("fail")
send(third, "say fine")
t.wait(function()
  return third.state == "done" and not has("FAILED")
end, "the session moves")
vim.wait(100)
press("<CR>")
t.equal(vim.w.abnormal_session, third.id)

-- By project: worktrees with their sessions, and those without one.
api.nvim_set_current_win(window("sessions"))
press("s")
t.wait(function()
  return has("empty")
end, "worktrees without a session are listed")
local text = table.concat(list(), "\n")
assert(text:find("demo\n    main\n    ● edit notes.txt\n    empty\n    other\n    %S+ [^\n]+\n    %S+ [^\n]+\n"), text)
put_cursor_on("^    empty")
press("<CR>")
press("<Esc>")
t.equal(store.sessions[4].cwd, main .. "-empty", "Enter on an empty worktree starts a session there")

-- A branch that the agent switches shows up after its turn.
t.git(other, "checkout", "-q", "-b", "renamed")
send(third, "say done")
t.wait(function()
  return has("renamed")
end, "the new branch is shown")

-- Closing.
vim.fn.confirm = function()
  return 2
end
put_cursor_on("edit notes")
press("x")
t.equal(#store.sessions, 4, "a session that waits closes only after a yes")
vim.fn.confirm = function()
  return 1
end
press("x")
t.equal(#store.sessions, 3)
for _ = 1, 3 do
  workspace.close_session(store.sessions[1])
end
t.equal(list()[2], "  No sessions. Press n to start one.")
t.equal(vim.w[window("chat")].abnormal_session, nil)
assert(window("prompt"), "the prompt window stays")
api.nvim_set_current_win(window("sessions"))
press("n")
press("<Esc>")
t.equal(#store.sessions, 1)
t.equal(sidebar.by_project, true)
