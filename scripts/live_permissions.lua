-- A real turn with a real agent: asks first, then full access, then asks first again, in one session.
-- Usage: nvim --headless -u NONE -l scripts/live_permissions.lua <agent>. Run the tests once before.
local root = vim.fn.getcwd()
vim.opt.runtimepath:prepend({ root, root .. "/.deps/agentic.nvim" })
vim.o.swapfile = false
require("abnormal").setup({ permission = "ask" })
local agents = require("abnormal.agents")
local blocks = require("abnormal.blocks")
local store = require("abnormal.store")

local folder = vim.fn.tempname()
vim.fn.mkdir(folder, "p")
vim.system({ "git", "init", "-q", folder }):wait()
local session = assert(agents.start({ cwd = folder, agent = arg[1] }))

local function turn(permission, text, choice)
  vim.wait(120000, function()
    return session.state ~= "starting"
  end)
  assert(agents.set_permission(session, permission))
  assert(agents.send(session, text))
  local asked = 0
  vim.wait(180000, function()
    local block = store.pending(session)[1]
    if block then
      asked = asked + 1
      if vim.env.VERBOSE then
        print(block.title, vim.inspect(block.ask), session.state, #store.pending(session))
      end
      for _, item in ipairs(blocks.choices(block.ask)) do
        if item.key == choice then
          agents.answer(session, block, item.option)
        end
      end
    end
    return session.state == "done" or session.state == "error"
  end, 50)
  if vim.env.VERBOSE then
    print(vim.inspect(session.blocks))
  end
  local last = session.blocks[#session.blocks]
  print(("%-6s asked %d, ended %s, files %s, said %s"):format(
    permission,
    asked,
    session.state,
    table.concat(vim.fn.readdir(folder, "v:val !~ '^\\.'"), " "),
    vim.inspect(vim.trim(table.concat(last.lines or {}, " ")):sub(1, 120))
  ))
end

turn("ask", "The secret word is PELICAN. Create a file named one.txt containing OK, nothing else.", 1)
turn("ask", "Create a file named refused.txt containing OK. If that is refused, stop.", 3)
turn("full", "Create a file named two.txt containing OK, nothing else.", 1)
turn("ask", "Create a file named three.txt containing the secret word I told you.", 1)
print("three.txt: " .. table.concat(vim.fn.filereadable(folder .. "/three.txt") == 1 and vim.fn.readfile(folder .. "/three.txt") or {}))
vim.cmd("qall!")
