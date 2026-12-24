local t = require("helpers")

local api = vim.api
-- A herdr that writes down what it is told.
local bin = vim.fn.tempname()
local log = bin .. "/log"
vim.fn.mkdir(bin, "p")
vim.fn.writefile({ "#!/bin/sh", 'echo "$@" >> ' .. log }, bin .. "/herdr")
vim.fn.setfperm(bin .. "/herdr", "rwxr-xr-x")
vim.env.PATH = bin .. ":" .. vim.env.PATH
vim.env.HERDR_PANE_ID, vim.env.HERDR_ENV = "p1", "1"

local store = require("abnormal.store")
local notices = {}
vim.o.columns, vim.o.lines = 200, 50
t.setup({
  notify = function(message)
    notices[#notices + 1] = message
  end,
})
local main, other = t.repository()
vim.fn.chdir(main)
local agents = require("abnormal.agents")
local view = require("abnormal.view")
local workspace = require("abnormal.workspace")
workspace.toggle()
vim.cmd.stopinsert()
workspace.new_session({ cwd = other })
vim.cmd.stopinsert()
local first, second = unpack(store.sessions)
t.wait(function()
  return first.state == "idle" and second.state == "idle"
end, "both sessions open")

local function reported()
  local states = {}
  for _, line in ipairs(vim.uv.fs_stat(log) and vim.fn.readfile(log) or {}) do
    states[#states + 1] = line:match("%-%-state (%S+) p1$")
  end
  return states
end

-- The first session is out of sight, the second one is on screen.
assert(agents.send(second, "say hello"))
t.wait(function()
  return second.state == "done"
end, "the visible one ends")
t.equal(notices, {}, "no message about what is on screen")
assert(agents.send(first, "edit notes.txt"))
t.wait(function()
  return first.state == "waiting"
end, "the hidden one asks")
t.equal(notices, { "edit notes.txt needs you" })
t.equal(first.unseen, true)

-- A waiting session comes before a working one.
assert(agents.send(second, "count long 100"))
t.equal(second.state, "working")
workspace.next_session()
t.equal(view.current, first)
t.equal(first.unseen, false)
t.wait(function()
  return second.state == "done"
end, "the other one ends out of sight")
t.equal(notices[2], "say hello is done")
t.wait(function()
  return #reported() >= 2 and reported()[#reported()] == "blocked"
end, "herdr shows that the user is needed: " .. table.concat(reported(), " "))

agents.answer(first, store.pending(first)[1], store.pending(first)[1].ask[1])
t.wait(function()
  return first.state == "done" and reported()[#reported()] == "idle"
end, "herdr shows that all is quiet")
workspace.next_session()
t.equal(view.current, second, "then the one that ended out of sight")
local message
vim.notify = function(text)
  message = text
end
workspace.next_session()
t.equal(message, "Nothing needs you")

-- Outside the workspace every session is out of sight, and the key comes back to it.
workspace.toggle()
assert(agents.send(second, "fail"))
t.wait(function()
  return second.state == "error"
end, "it fails")
t.equal(notices[#notices], "say hello failed")
workspace.next_session()
assert(workspace.is_open())
t.equal(view.current, second)

-- Without focus the terminal is asked for a desktop notification, except in herdr.
local sent = {}
api.nvim_ui_send = function(text)
  sent[#sent + 1] = text
end
api.nvim_exec_autocmds("FocusLost", {})
assert(agents.send(second, "say quiet"))
t.wait(function()
  return second.state == "done"
end, "it ends")
t.equal(sent, {})
vim.env.HERDR_ENV, vim.env.TMUX = nil, "1"
assert(agents.send(second, "say loud"))
t.wait(function()
  return second.state == "done"
end, "it ends")
t.equal(sent, { "\27Ptmux;\27\27]9;say hello is done\27\27\\\27\\" })

-- The agent itself must not report to herdr, and Neovim gives the pane back when it exits.
t.equal(require("agentic.config").acp_providers["abnormal-fake-agent"].env.HERDR_PANE_ID, "")
api.nvim_exec_autocmds("VimLeavePre", {})
t.wait(function()
  return table.concat(vim.fn.readfile(log), "\n"):find("pane release%-agent %-%-source abnormal.nvim %-%-agent abnormal")
end, "the pane is released")
