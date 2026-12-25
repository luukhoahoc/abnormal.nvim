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

-- Types into the list that is open and takes the first match.
local function choose(query)
  t.wait(function()
    return vim.bo.filetype == "abnormal-palette-input"
  end, "the list opens")
  api.nvim_buf_set_lines(0, 0, -1, false, { query })
  vim.cmd("doautocmd TextChanged")
  api.nvim_feedkeys(vim.keycode("<CR>"), "xt", false)
  t.wait(function()
    return vim.bo.filetype ~= "abnormal-palette-input" or api.nvim_buf_get_lines(0, 0, 1, false)[1] == ""
  end, "the list closes")
end

local function choose_branch(query)
  press_in_sidebar("w")
  choose(query)
end

local function wait_for_session(count, message)
  t.wait(function()
    return #store.sessions == count and store.sessions[count].state == "idle"
  end, message)
  vim.cmd.stopinsert()
  return store.sessions[count]
end

-- A new branch and its folder, with a session in it.
choose_branch("feature/login")
choose("")
local session = wait_for_session(2, "a session starts in the new worktree")
local path = main .. "-feature-login"
t.equal({ session.cwd, session.branch, session.root }, { path, "feature/login", main })
t.equal(vim.fn.readfile(path .. "/notes.txt"), { "one", "two" })

-- A branch that exists is checked out. One that a worktree has already gets its session there.
t.git(main, "branch", "waiting")
choose_branch("waiting")
t.equal(wait_for_session(3, "an existing branch works too").branch, "waiting")
choose_branch("other")
t.equal(wait_for_session(4, "a session starts in the worktree that is there").cwd, other)

-- A branch of a remote gets a local one that pushes to it. A new one that starts there does not.
local remote = vim.fn.tempname()
t.git(main, "clone", "-q", "--bare", main, remote)
t.git(main, "remote", "add", "origin", remote)
t.git(remote, "branch", "shared")
t.git(main, "fetch", "-q")
t.git(main, "remote", "set-head", "origin", "waiting")
choose_branch("shared")
session = wait_for_session(5, "a branch of a remote works too")
t.equal(session.branch, "shared")
t.equal(t.git(session.cwd, "rev-parse", "--abbrev-ref", "@{upstream}"), "origin/shared")
workspace.delete_worktree({ root = main, path = session.cwd })
wait_for_notice("Deleted " .. session.cwd)
t.git(main, "branch", "-D", "shared")

local found
worktree.branches(main, function(branches)
  found = vim.tbl_map(function(branch)
    return (branch.remote or "") .. ":" .. branch.name
  end, branches)
end)
t.wait(function()
  return found ~= nil
end, "the branches are read")
table.sort(found)
t.equal(found, { ":feature/login", ":main", ":other", ":waiting", "origin:shared" })

t.git(other, "commit", "-q", "--allow-empty", "-m", "only on other")
choose_branch("from-other")
choose("other")
session = wait_for_session(5, "a new branch can start from another one")
t.equal(t.git(session.cwd, "rev-parse", "HEAD"), t.git(other, "rev-parse", "HEAD"))
choose_branch("from-remote")
choose("origin/shared")
session = wait_for_session(6, "a new branch can start from a remote")
t.equal(t.git(main, "for-each-ref", "--format=%(upstream)", "refs/heads/from-remote"), "")

choose_branch("not a branch")
choose("")
wait_for_notice("not a valid branch name")
t.equal(#store.sessions, 6)
session = store.sessions[2]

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
t.equal(#store.sessions, 6, "its session stays too")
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
t.equal(#store.sessions, 5)
t.git(main, "show-ref", "--verify", "--quiet", "refs/heads/feature/login")
assert(vim.uv.fs_stat(other))
t.wait(function()
  return #worktree.known[main] == 5
end, "the list of worktrees is updated")
