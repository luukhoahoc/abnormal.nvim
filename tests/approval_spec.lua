local t = require("helpers")
local agents = require("abnormal.agents")
local agy = require("abnormal.agy")
local bars = require("abnormal.bars")
local store = require("abnormal.store")
local view = require("abnormal.view")
local workspace = require("abnormal.workspace")

local api = vim.api
local script = vim.fn.getcwd() .. "/tests/fake_agent.py"
local log = vim.fn.tempname()
vim.env.FAKE_AGENT_LOG = log
vim.o.columns, vim.o.lines = 200, 50
t.setup({
  agents = {
    -- Like omp and agy: another process for each setting.
    flags = {
      command = "python3",
      args = { script, "--rule=own" },
      permissions = {
        agent = {},
        ask = {
          args = function()
            return { script, "--rule=ask" }
          end,
        },
        full = { args = { script, "--rule=full" } },
      },
    },
    -- Like Claude Code and Codex: a mode of the session. Its own config never asks.
    modes = {
      command = "python3",
      args = { script, "--modes" },
      permission = "ask",
      permissions = { agent = {}, ask = { mode = "careful" }, full = { mode = "free" } },
    },
    broken = {
      command = "python3",
      args = { script, "--modes" },
      permissions = { agent = {}, ask = { mode = "refused" } },
    },
  },
})
local main = t.repository()
local notes = main .. "/notes.txt"

local function reaches(session, state)
  t.wait(function()
    return session.state == state
  end, "the session becomes " .. state .. ", it is " .. session.state)
end

local function count(text)
  local found = 0
  for _, line in ipairs(vim.fn.readfile(log)) do
    found = found + (line == text and 1 or 0)
  end
  return found
end

local function lines_in_file()
  return #vim.fn.readfile(notes)
end

-- Sends an edit and returns whether the agent asked. The question is refused.
local function asks(session)
  local before = lines_in_file()
  assert(agents.send(session, "edit notes.txt"))
  t.wait(function()
    return session.state == "waiting" or session.state == "done"
  end, "the edit ends or needs an answer, not " .. session.state)
  if session.state == "done" then
    t.equal(lines_in_file(), before + 1, "it wrote without asking")
    return false
  end
  t.equal(lines_in_file(), before, "nothing is written before the answer")
  agents.answer(session, store.pending(session)[1], { kind = "reject_once", optionId = "reject_once" })
  reaches(session, "done")
  t.equal(lines_in_file(), before)
  return true
end

-- The default of the agent goes before the general one.
local modes = agents.start({ cwd = main, agent = "modes" })
local flags = agents.start({ cwd = main, agent = "flags" })
t.equal({ modes.permission, flags.permission }, { "ask", "agent" })

for _, session in ipairs({ modes, flags }) do
  for _, permission in ipairs({ "ask", "full", "ask", "agent", "ask" }) do
    t.wait(function()
      return session.state ~= "starting"
    end, "the session is ready")
    local conversation = #session.blocks
    assert(agents.set_permission(session, permission))
    t.equal(asks(session), permission == "ask", session.agent .. " with " .. permission)
    t.equal(#session.blocks, conversation + 2, "one prompt and one edit are added, and nothing is lost or repeated")
  end
end
t.equal(modes.mode, "careful")

-- Both processes of an agent stay in step: the one that is left closes the session first.
t.equal(count("--rule=ask load fake-1") > 1, true)
t.equal(count("--rule=ask close fake-1"), count("--rule=ask load fake-1"))

-- Going through the settings without sending starts nothing.
local loads = #vim.fn.readfile(log)
for _, permission in ipairs({ "full", "agent", "ask" }) do
  agents.set_permission(flags, permission)
end
vim.wait(100)
t.equal(#vim.fn.readfile(log), loads)

-- The agent may leave the mode by itself, for example after a plan. The next message puts it back.
assert(agents.send(modes, "switch free"))
reaches(modes, "done")
t.equal(modes.mode, "free")
t.equal(asks(modes), true)

-- Not during a turn, because that turn would go on with the old setting.
assert(agents.send(flags, "count slow 30"))
t.equal(agents.set_permission(flags, "full"), false)
t.equal(flags.permission, "ask")
reaches(flags, "done")

-- When the agent refuses the mode, nothing runs and the message is kept.
local broken = agents.start({ cwd = main, agent = "broken" })
reaches(broken, "idle")
agents.set_permission(broken, "ask")
local before = lines_in_file()
assert(agents.send(broken, "edit notes.txt"))
reaches(broken, "error")
vim.wait(100)
t.equal(lines_in_file(), before)
t.equal(t.lines(agents.prompt_buffer(broken))[1], "edit notes.txt")
assert(broken.blocks[#broken.blocks].lines[1]:find('did not switch to "asks first", so nothing was sent', 1, true))

-- The setting is always on the bars, and full access stands out.
assert(bars.text("chat", flags, 100):find("asks first", 1, true))
agents.set_permission(flags, "full")
for _, panel in ipairs({ "chat", "prompt" }) do
  assert(bars.text(panel, flags, 100):find("%#AbFull# FULL ACCESS %*", 1, true), bars.text(panel, flags, 100))
end

-- The key goes round, and skips what the agent does not offer.
vim.g.mapleader = " "
vim.fn.chdir(main)
workspace.show_session(flags)
local function press(keys)
  api.nvim_feedkeys(keys, "xt", false)
end
local seen = {}
for _ = 1, 3 do
  press(" jm")
  seen[#seen + 1] = flags.permission
end
t.equal(seen, { "agent", "ask", "full" })
workspace.show_session(broken)
press(" jm")
t.equal(broken.permission, "agent")

-- Another agent for a new session.
vim.ui.select = function(items, _, callback)
  assert(vim.list_contains(items, "flags") and vim.list_contains(items, "modes"))
  callback("modes")
end
press(" jA")
vim.cmd.stopinsert()
t.equal({ view.current.agent, view.current.permission, view.current.cwd }, { "modes", "ask", main })

-- The settings folder for agy: a strict copy of the settings, and links for the rest.
local home = vim.fn.tempname()
vim.fn.mkdir(home .. "/antigravity-cli/conversations", "p")
vim.fn.writefile({ "login" }, home .. "/token")
local settings = '{"toolPermission":"always-proceed","model":"one","permissions":{"allow":["command(*)"]}}'
vim.fn.writefile({ settings }, home .. "/antigravity-cli/settings.json")
local folder = agy.asking_folder(home)
local copy = folder .. "/antigravity-cli/settings.json"
t.equal(vim.json.decode(vim.fn.readblob(copy)), { toolPermission = "strict", model = "one" })
t.equal(vim.fn.readfile(home .. "/antigravity-cli/settings.json"), { settings }, "the real settings stay")
t.equal(vim.uv.fs_readlink(folder .. "/token"), home .. "/token")
vim.fn.writefile({ "new" }, folder .. "/antigravity-cli/conversations/one")
t.equal(vim.fn.readfile(home .. "/antigravity-cli/conversations/one"), { "new" }, "both share the history")
t.equal(agy.asking_folder(home), folder)
