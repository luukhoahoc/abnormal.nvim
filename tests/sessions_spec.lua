local t = require("helpers")
local agents = require("abnormal.agents")
local store = require("abnormal.store")

t.setup()
local main, other = t.repository()
local first, second = agents.start({ cwd = main }), agents.start({ cwd = other })
t.equal({ first.project, first.branch, first.root, first.worktree }, { "demo", "main", main, main })
t.equal({ second.project, second.branch, second.root, second.worktree }, { "demo", "other", main, other })

-- A prompt sent before the agent is ready waits for it.
t.equal(first.state, "starting")
assert(agents.send(first, "count first 60"))
t.wait(function()
  return second.state == "idle"
end, "the second session opens")
assert(agents.send(second, "count second 60"))

local both_working = false
t.wait(function()
  both_working = both_working or first.state == "working" and second.state == "working"
  return first.state == "done" and second.state == "done"
end, "both sessions finish")
assert(both_working, "the sessions must run at the same time")
for session, name in pairs({ [first] = "first", [second] = "second" }) do
  t.equal({ session.blocks[1].kind, session.blocks[2].kind, #session.blocks }, { "user", "text", 2 })
  for index = 1, 60 do
    t.equal(session.blocks[2].lines[index], name .. "-" .. index, "text stays in its own session")
  end
end

-- agentic.nvim describes the current folder in the first prompt. That must be the folder of the session.
local third = agents.start({ cwd = other })
assert(agents.send(third, "/echo"))
t.wait(function()
  return third.state == "done"
end, "the command finishes")
t.equal(third.blocks[2].lines, { "/echo" }, "nothing is added to a command")
assert(agents.send(third, "context"))
t.wait(function()
  return third.state == "done"
end, "the agent repeats its context")
local context = table.concat(third.blocks[4].lines, "\n")
assert(context:find("Current branch: other", 1, true) and context:find("Project root: " .. other, 1, true), context)

-- The diff is known before the answer, and nothing is written until then.
local function ask_edit(session)
  assert(agents.send(session, "edit notes.txt"))
  t.wait(function()
    return session.state == "waiting"
  end, "the agent asks")
  return store.pending(session)[1]
end

local block = ask_edit(first)
t.equal(block.edits, { { path = "notes.txt", old = { "one" }, new = { "one", "added by fake-1" } } })
t.equal(vim.fn.readfile(main .. "/notes.txt"), { "one", "two" })
agents.answer(first, block, block.ask[1])
t.wait(function()
  return first.state == "done"
end, "the edit finishes")
t.equal(block.status, "completed")
t.equal(vim.fn.readfile(main .. "/notes.txt"), { "one", "added by fake-1", "two" })
t.equal(vim.fn.readfile(other .. "/notes.txt"), { "one", "two" }, "the other worktree is untouched")

block = ask_edit(second)
agents.answer(second, block, block.ask[3])
t.wait(function()
  return second.state == "done"
end, "the refusal finishes")
t.equal({ block.status, block.rejected }, { "failed", true })
t.equal(vim.fn.readfile(other .. "/notes.txt"), { "one", "two" }, "a refused edit writes nothing")

-- The permission request carries a shorter title. The full command must stay.
assert(agents.send(first, "run echo a long command"))
t.wait(function()
  return first.state == "waiting"
end, "the agent asks to run")
t.equal(store.pending(first)[1].title, "echo a long command")
agents.stop(first)
t.wait(function()
  return first.state == "done"
end, "stopping ends the turn")
t.equal(store.pending(first), {})

assert(agents.send(second, "fail"))
t.wait(function()
  return second.state == "error"
end, "an error is shown")
t.equal(second.blocks[#second.blocks].lines, { "The fake agent failed" })
