-- Sessions of a Neovim that is gone. This file also runs in that other Neovim, with EARLIER_RUN set.
local t = require("helpers")
local agents = require("abnormal.agents")
local history = require("abnormal.history")
local state = require("abnormal.state")
local store = require("abnormal.store")
local view = require("abnormal.view")
local workspace = require("abnormal.workspace")

local api = vim.api
vim.o.columns, vim.o.lines = 200, 50
t.setup()

local function reaches(session, name)
  t.wait(function()
    return session.state == name
  end, "session " .. session.title .. " becomes " .. name .. ", it is " .. session.state)
end

if vim.env.EARLIER_RUN then
  local places = vim.split(vim.env.EARLIER_RUN, ":")
  for index, text in ipairs({ "say one", "say two", "say three", "say four" }) do
    local session = agents.start({ cwd = places[index], permission = index == 2 and "ask" or nil })
    reaches(session, "idle")
    assert(agents.send(session, text))
    reaches(session, "done")
    -- The order in the list depends on the time, which counts in seconds.
    session.updated_at = os.time() - 100 + index
    history.save(session)
  end
  agents.start({ cwd = places[1] })
  vim.wait(20000, function()
    return false
  end)
  return
end

local main, other = t.repository()
local gone, missing = vim.fn.tempname(), vim.fn.tempname()
vim.fn.mkdir(gone, "p")
vim.fn.mkdir(missing, "p")
vim.fn.chdir(main)

local function saved()
  return state.read().sessions or {}
end

local root = vim.env.PWD
local earlier = vim.system({ vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-c", "luafile tests/run.lua" }, {
  cwd = root,
  env = { EARLIER_RUN = table.concat({ main, other, gone, missing }, ":") },
})
t.wait(function()
  return #saved() == 4 and vim.iter(saved()):all(function(entry)
    return entry.updated_at < os.time() - 50
  end)
end, "the other Neovim saves its sessions, without the one that has no messages")
assert(history.is_open_elsewhere({ agent = "fake", acp_id = "fake-1" }))
earlier:kill("sigkill")
earlier:wait()
assert(not history.is_open_elsewhere({ agent = "fake", acp_id = "fake-1" }), "a Neovim that was killed does not keep its sessions")

local function window(name)
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].abnormal_panel == name then
      return win
    end
  end
end

local function shown(name)
  return table.concat(t.lines(api.nvim_win_get_buf(window(name))), "\n")
end

local function find(title)
  for _, session in ipairs(store.sessions) do
    if session.title == title then
      return session
    end
  end
end

local function open_from_sidebar(title)
  api.nvim_set_current_win(window("sessions"))
  api.nvim_win_set_cursor(0, { 1, 0 })
  assert(vim.fn.search(title) > 0, title .. " is not in the sidebar")
  workspace.open_under_cursor()
end

-- The newest conversation of this folder opens by itself. The others wait in the sidebar.
vim.fn.delete(gone, "rf")
workspace.toggle()
local one, two = find("say one"), find("say two")
t.equal(view.current, one)
reaches(one, "idle")
t.equal(vim.tbl_map(function(session)
  return session.title
end, store.sessions), { "say four", "say three", "say two", "say one" })
t.equal(#store.opened(), 1, "no agent starts for the others")
view.draw()
assert(shown("sessions"):find("EARLIER.*say four.*say three.*say two"), shown("sessions"))

-- The agent sends the conversation again. What agentic.nvim added to the first message stays out.
t.equal({ one.blocks[1].kind, one.blocks[1].lines }, { "user", { "an old message" } })
t.equal({ one.blocks[2].tool, one.blocks[2].edits }, { "edit", { { path = "notes.txt", old = {}, new = { "one", "two" } } } }, "an old edit is not compared with the file of today")
t.equal(one.blocks[3].lines, { "an old answer" })
t.equal(one.blocks[4].status, "stopped", "a step that was interrupted does not look busy")
assert(shown("chat"):find("an old answer"))
t.wait(function()
  return one.usage ~= nil
end, "the token count arrives")
assert(one.updated_at < os.time() - 50, "looking at a conversation does not make it new")
assert(agents.send(one, "say more"))
reaches(one, "done")
t.equal(one.title, "say one")
assert(one.updated_at > os.time() - 50)

-- The session keeps its folder and its permission.
open_from_sidebar("say two")
reaches(two, "idle")
t.equal({ two.cwd, two.permission, two.branch }, { other, "ask", "other" })
assert(agents.send(two, "edit notes.txt"))
reaches(two, "waiting")
agents.answer(two, store.pending(two)[1], { kind = "allow_once", optionId = "allow_once" })
reaches(two, "done")
t.equal(#vim.fn.readfile(other .. "/notes.txt"), 3, "the edit lands in the worktree of the session")

-- A folder that was deleted, and a conversation the agent no longer has.
open_from_sidebar("say three")
t.equal({ find("say three").state, view.current }, { "saved", two }, "nothing starts in a folder that is gone")
local four = find("say four")
four.acp_id = "forgotten"
open_from_sidebar("say four")
reaches(four, "error")
t.equal(#four.blocks, 1)
four.acp_id = "fake-4"
open_from_sidebar("say four")
reaches(four, "idle")
t.equal(four.blocks[1].lines, { "an old message" }, "a second try works")
view.draw()
assert(not shown("chat"):find("could not open"), shown("chat"))

-- :Abnormal open goes to the last session of a folder and starts one only when there is none.
local count = #store.sessions
require("abnormal").command({ "open", other })
t.equal({ view.current, #store.sessions }, { two, count })
require("abnormal").command({ "open", main })
t.equal({ view.current, #store.sessions }, { one, count })
require("abnormal").command({ "open" })
assert(workspace.is_open(), "opening it twice does not close it")
workspace.open("/no/such/folder")
t.equal({ view.current, #store.sessions }, { one, count })
view.open_session(four)

-- Closing a session forgets it. Another one that is open comes next, not one of an earlier run.
workspace.close_session(four)
t.equal(view.current, two)
workspace.close_session(two)
t.equal(view.current, one)
workspace.close_session(one)
t.equal(view.current, nil)
t.equal(vim.tbl_map(function(entry)
  return entry.title
end, saved()), { "say four", "say three" }, "only the entry with the changed id is left of the three")

-- Neovims that save at the same moment keep what the others wrote, also after one of them crashed while it saved.
local state = require("abnormal.state")
vim.fn.writefile({}, state.path() .. ".lock")
assert(vim.uv.fs_utime(state.path() .. ".lock", 1, 1))
state.update(function() end)
vim.fn.writefile({}, state.path() .. ".lock")
state.update(function()
  assert(vim.uv.fs_stat(state.path() .. ".lock").mtime.sec >= os.time() - 1, "a lock of a moment ago is waited for")
end)
t.equal(vim.uv.fs_stat(state.path() .. ".lock"), nil)
local script = [[lua
  vim.opt.runtimepath:prepend(vim.env.ROOT)
  for index = 1, 50 do
    require("abnormal.state").update(function(data)
      data.marks = data.marks or {}
      data.marks[vim.env.WRITER .. index] = true
    end)
  end
]]
local writers = vim.tbl_map(function(writer)
  local command = { vim.v.progpath, "--headless", "-u", "NONE", "-i", "NONE", "-c", script:gsub("\n", " "), "-c", "qall!" }
  return vim.system(command, { env = { ROOT = vim.fn.fnamemodify(package.searchpath("helpers", package.path), ":h:h"), WRITER = writer } })
end, { "a", "b", "c" })
for _, writer in ipairs(writers) do
  t.equal(writer:wait().code, 0)
end
t.equal(vim.tbl_count(state.read().marks), 150)
