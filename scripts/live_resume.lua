-- Stops Neovim after a real conversation, and opens the conversation again in a second Neovim.
-- Usage: NVIM_APPNAME=abnormal-live nvim --headless -u NONE -l scripts/live_resume.lua <agent>
-- NVIM_APPNAME keeps the saved session away from your own.
local root = vim.fn.getcwd()
local agent, folder = arg[1], arg[2]

if not folder then
  folder = vim.fn.tempname()
  vim.system({ "git", "init", "-q", folder }):wait()
  for _ = 1, 2 do
    local result = vim.system({ vim.v.progpath, "--headless", "-u", "NONE", "-l", arg[0], agent, folder }, { text = true }):wait()
    print(result.stdout .. result.stderr)
  end
  return
end

vim.opt.runtimepath:prepend({ root, root .. "/.deps/agentic.nvim" })
vim.o.swapfile = false
require("abnormal").setup({ permission = "full" })
local agents = require("abnormal.agents")
local history = require("abnormal.history")

history.restore()
local session = history.last_in(folder)

local function wait()
  vim.wait(180000, function()
    return session.state ~= "starting" and session.state ~= "working"
  end, 50)
  -- The title may come after the answer.
  vim.wait(8000, function()
    return session.named and not session.asking_title
  end, 50)
end

local function send(text)
  assert(agents.send(session, text))
  wait()
end

if session then
  assert(agents.resume(session))
  wait()
  print("opened again: " .. session.state .. ", " .. session.title .. "\n" .. vim.inspect(session.blocks))
  send("What is the secret word? Answer with that word only.")
  print("answer: " .. vim.inspect(session.blocks[#session.blocks].lines))
else
  session = assert(agents.start({ cwd = folder, agent = agent }))
  send("The secret word is PELICAN. Create a file named one.txt containing OK, nothing else.")
  send("Run the shell command: cat one.txt")
  print("first run: " .. session.state .. ", " .. session.title .. ", " .. #session.blocks .. " blocks")
end
vim.cmd("qall!")
