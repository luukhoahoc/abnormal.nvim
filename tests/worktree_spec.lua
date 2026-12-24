local t = require("helpers")
local store = require("abnormal.store")
local worktree = require("abnormal.worktree")

local api = vim.api
local notices, question = {}, nil
vim.notify = function(text)
  notices[#notices + 1] = text
end
vim.fn.confirm = function(text)
  question = text
  return 1
end
local function wait_for_notice(text)
  t.wait(function()
    return table.concat(notices, "\n"):find(text, 1, true) ~= nil
  end, "the user is told: " .. text)
end

vim.o.columns, vim.o.lines = 200, 50
t.setup()
local main, other = t.repository()
vim.fn.chdir(main)
local workspace = require("abnormal.workspace")
workspace.toggle()
vim.cmd.stopinsert()

local function press_in_sidebar(key)
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].abnormal_panel == "sessions" then
      api.nvim_set_current_win(win)
    end
  end
  api.nvim_feedkeys(key, "xt", false)
end

local function create(branch)
  vim.ui.input = function(_, callback)
    callback(branch)
  end
  press_in_sidebar("w")
end

-- A new branch and its folder, with a session in it.
create("feature/login")
t.wait(function()
  return #store.sessions == 2
end, "a session starts in the new worktree")
local path = main .. "-feature-login"
local session = store.sessions[2]
t.equal({ session.cwd, session.branch, session.root }, { path, "feature/login", main })
t.equal(vim.fn.readfile(path .. "/notes.txt"), { "one", "two" })
t.wait(function()
  return session.state == "idle"
end, "the session opens")

-- A branch that exists is checked out. One that is checked out elsewhere is refused.
t.git(main, "branch", "waiting")
create("waiting")
t.wait(function()
  return #store.sessions == 3
end, "an existing branch works too")
t.equal(store.sessions[3].branch, "waiting")
create("other")
wait_for_notice("already")
create("not a branch")
wait_for_notice("not a valid branch name")
t.equal(#store.sessions, 3)

-- Nothing is deleted while there is something to lose.
local place = { root = main, path = path }
workspace.delete_worktree({ root = main, path = main })
wait_for_notice("the main folder")
vim.fn.writefile({ "new" }, path .. "/new.txt")
workspace.delete_worktree(place)
wait_for_notice("The worktree stays.")
assert(question:find(path, 1, true) and question:find(".env", 1, true), question)
vim.fn.delete(path .. "/new.txt")
vim.fn.writefile({ "changed" }, path .. "/notes.txt")
notices = {}
workspace.delete_worktree(place)
wait_for_notice("The worktree stays.")
t.equal(vim.fn.readfile(path .. "/notes.txt"), { "changed" })
t.equal(#store.sessions, 3, "its session stays too")
t.git(path, "checkout", "-q", ".")

vim.cmd("tabnew " .. path .. "/notes.txt")
vim.api.nvim_buf_set_lines(0, 0, -1, false, { "unsaved" })
workspace.delete_worktree(place)
wait_for_notice("unsaved changes")
vim.cmd("bwipeout!")

assert(require("abnormal.agents").send(session, "edit notes.txt"))
t.wait(function()
  return session.state == "waiting"
end, "the agent asks")
workspace.delete_worktree(place)
wait_for_notice("still working")
assert(vim.uv.fs_stat(path))
require("abnormal.agents").stop(session)
t.wait(function()
  return session.state == "done"
end, "the agent stops")

-- A clean one goes, with its sessions. The branch and the other worktrees stay.
workspace.delete_worktree(place)
wait_for_notice("Deleted " .. path)
t.equal(vim.uv.fs_stat(path), nil)
t.equal(#store.sessions, 2)
t.git(main, "show-ref", "--verify", "--quiet", "refs/heads/feature/login")
assert(vim.uv.fs_stat(other))
t.wait(function()
  return #worktree.known[main] == 3
end, "the list of worktrees is updated")
