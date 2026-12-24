-- Titles that come from the agent, and an agent process that dies.
local t = require("helpers")
local agents = require("abnormal.agents")
local store = require("abnormal.store")
local workspace = require("abnormal.workspace")

t.setup({
  agents = {
    fake = { title_command = "/title" },
    broken = { command = "sh", args = { "-c", "sleep 0.2; exit 1" }, permissions = { agent = {} } },
  },
})
local main, other = t.repository()
local one, two = agents.start({ cwd = main }), agents.start({ cwd = other })

local function reaches(session, state)
  t.wait(function()
    return session.state == state
  end, "session " .. session.id .. " becomes " .. state .. ", it is " .. session.state)
end

local function texts(session, kind)
  local found = {}
  for _, block in ipairs(session.blocks) do
    if block.kind == kind then
      found[#found + 1] = vim.trim(table.concat(block.lines, "\n"))
    end
  end
  return found
end

reaches(one, "idle")
reaches(two, "idle")
agents.send(one, "say hello")
t.equal(one.title, "say hello", "the prompt stands in for the title")
t.wait(function()
  return one.title == "Named 1" and not one.asking_title
end, "the agent names the session")
t.equal(texts(one, "text"), { "hello" }, "the reply to the title request stays out of the chat")
agents.send(one, "say again")
reaches(one, "done")
t.equal(one.title, "Named 1", "a named session is not asked again")

-- Both sessions share one process, so both stop.
agents.send(two, "die")
reaches(two, "error")
reaches(one, "error")
t.equal(texts(two, "text"), { "last words" })
t.equal(#texts(one, "error"), 1, "the user is told once")

-- The next message starts the agent and loads the same conversation, in the folder of the session.
local acp_id = two.acp_id
assert(agents.send(two, "context"))
t.wait(function()
  return two.state == "done" and #texts(two, "text") == 2
end, "the session works again")
t.equal(two.acp_id, acp_id)
t.equal(texts(two, "user"), { "die", "context" }, "old messages are not added twice")
agents.send(two, "edit notes.txt")
reaches(two, "waiting")
agents.answer(two, store.pending(two)[1], { kind = "allow_once", optionId = "allow_once" })
reaches(two, "done")
t.equal(#vim.fn.readfile(other .. "/notes.txt"), 3, "the edit lands in the worktree of the session")
t.equal(#vim.fn.readfile(main .. "/notes.txt"), 2)

-- The other session comes back on its own.
assert(agents.send(one, "say back"))
t.wait(function()
  return one.state == "done"
end, "the first session works again")
t.equal(texts(one, "text")[3], "back")

-- An agent that does not start leaves the windows as they are.
vim.o.columns, vim.o.lines = 200, 50
workspace.new_session({ cwd = main, agent = "broken" })
local function panels()
  return vim.tbl_map(function(win)
    return vim.w[win].abnormal_panel
  end, vim.api.nvim_tabpage_list_wins(0))
end
t.equal(panels(), { "sessions", "chat", "prompt", "changes" })
reaches(store.sessions[3], "error")
vim.wait(100)
t.equal(panels(), { "sessions", "chat", "prompt", "changes" })
