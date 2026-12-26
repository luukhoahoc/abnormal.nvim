local t = require("helpers")
local agents = require("abnormal.agents")
local bars = require("abnormal.bars")
local store = require("abnormal.store")
local view = require("abnormal.view")
local workspace = require("abnormal.workspace")

local api = vim.api
local script = vim.fn.getcwd() .. "/tests/fake_agent.py"
vim.o.columns, vim.o.lines = 200, 50
t.setup({
  agent = "models",
  agents = {
    models = {
      command = "python3",
      args = { script, "--models" },
      permissions = { agent = {}, ask = {}, full = { args = { script, "--models", "--full" } } },
    },
  },
})
local messages = {}
vim.notify = function(text)
  messages[#messages + 1] = text
end
vim.fn.chdir((t.repository()))

local function press(keys)
  api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
end

local function reaches(session, state)
  t.wait(function()
    return session.state == state
  end, "the session becomes " .. state .. ", it is " .. session.state)
end

local function palette_lines()
  for _, win in ipairs(api.nvim_list_wins()) do
    local buf = api.nvim_win_get_buf(win)
    if vim.bo[buf].filetype == "abnormal-palette" then
      return t.lines(buf)
    end
  end
end

-- Sends a command the way the user does, from the prompt.
local function send(text)
  view.go_to("prompt")
  api.nvim_buf_set_lines(0, 0, -1, false, { text })
  workspace.send_prompt()
end

local function answer(session, text)
  assert(agents.send(session, text))
  t.wait(function()
    local block = session.blocks[#session.blocks]
    return session.state == "done" and block.kind == "text"
  end, "the agent answers")
  return vim.trim(session.blocks[#session.blocks].lines[1])
end

workspace.open()
local session = store.sessions[1]
reaches(session, "idle")
t.equal(session.model, "Small")
assert(bars.text("prompt", session, 100):find("Small", 1, true), "the prompt says which model answers")

-- Both commands are in the menu of every agent, once, and before those of the agent.
local slash = require("agentic.acp.slash_commands")
view.go_to("prompt")
t.wait(function()
  return #slash.complete_func(0, "") > 0
end, "the commands arrive")
local names = vim.tbl_map(function(item)
  return item.word
end, slash.complete_func(0, ""))
t.equal(names, { "model", "agent", "usage", "new" })

-- /model shows the models, the current one first, and sends nothing to the agent.
send("/model")
local lines = palette_lines()
assert(lines and lines[1]:find("● Small", 1, true) and lines[2]:find("Large", 1, true), vim.inspect(lines))
t.equal(t.lines(agents.prompt_buffer(session)), { "" })
press("<Esc>")
t.equal(#session.blocks, 0)

-- From Insert mode, what comes next is typed into the list.
view.go_to("prompt")
press("i/model<CR>lar")
t.equal(vim.bo.filetype, "abnormal-palette-input")
t.equal(t.lines(0), { "lar" })
press("<Esc>")

-- A name behind it searches.
send("/model large")
t.equal(#palette_lines(), 1)
press("<CR>")
t.wait(function()
  return session.model == "Large"
end, "the model changes")
t.equal(session.state, "idle")
t.equal(answer(session, "model"), "large")

-- The agent forgets the choice when another process continues the session.
agents.set_permission(session, "full")
t.equal(answer(session, "model"), "large")
t.equal(session.model, "Large")

-- What the agent changes by itself counts too.
assert(agents.send(session, "use small"))
reaches(session, "done")
t.equal(session.model, "Small")
agents.set_permission(session, "agent")
t.equal(answer(session, "model"), "small")

-- A model that does not work leaves the old one, and a message written in the meantime is still sent.
messages = {}
assert(agents.set_model(session, "broken"))
t.equal(session.state, "starting")
assert(agents.send(session, "model"))
t.wait(function()
  return session.state == "done" and session.blocks[#session.blocks].kind == "text"
end, "the message is sent")
t.equal(vim.trim(session.blocks[#session.blocks].lines[1]), "small")
assert(messages[1]:find("No key for this model", 1, true), vim.inspect(messages))

-- Not in the middle of a turn.
assert(agents.send(session, "run ls"))
reaches(session, "waiting")
t.equal(agents.set_model(session, "large"), false)
agents.answer(session, store.pending(session)[1], { kind = "reject_once", optionId = "reject_once" })
reaches(session, "done")

-- /agent starts a session with another agent, by name or from a list.
local offered
vim.ui.select = function(items, _, callback)
  offered = items
  callback(nil)
end
send("/agent")
assert(vim.list_contains(offered, "fake"), vim.inspect(offered))
send("/agent fake")
t.equal(#store.sessions, 2)
t.equal(view.current.agent, "fake")
reaches(view.current, "idle")

-- An agent without models gets its own /model command.
send("/model")
t.equal(palette_lines(), nil)
reaches(view.current, "done")
t.equal(view.current.blocks[1].lines, { "/model" })
