local t = require("helpers")
local store = require("abnormal.store")

local api = vim.api
local notices = {}
vim.notify = function(text)
  notices[#notices + 1] = text
end
vim.o.columns, vim.o.lines = 200, 50
vim.cmd("runtime plugin/abnormal.lua")
t.setup()
local main, other = t.repository()
vim.fn.chdir(main)

local function prompt()
  return table.concat(t.lines(require("abnormal.agents").prompt_buffer(store.sessions[1])), "\n")
end

local function in_file(path, keys)
  vim.cmd("tabnew " .. path)
  api.nvim_feedkeys(vim.keycode("<Esc>" .. keys), "xt", false)
end

-- Nothing starts when there is nothing to add.
vim.cmd("Abnormal add")
assert(notices[1]:find("Go to a file first", 1, true))
in_file("notes.txt", ":Abnormal add problems<CR>")
assert(notices[2]:find("no problems", 1, true))
t.equal(#store.sessions, 0)

-- A line opens the workspace, with the cursor behind it in the prompt.
in_file("notes.txt", "G:Abnormal add<CR>")
t.equal(#store.sessions, 1)
t.equal(prompt(), "- `notes.txt:2`: ")
t.equal(vim.w.abnormal_panel, "prompt")

-- The rest goes below it. A file outside of the folder of the session has its whole path.
in_file("notes.txt", "ggVG:Abnormal add<CR>")
in_file(other .. "/notes.txt", ":Abnormal add file<CR>")
t.equal(prompt(), ("- `notes.txt:2`:\n- `notes.txt:1-2`:\n- `%s/notes.txt`: "):format(other))
t.equal(#store.sessions, 1)

vim.cmd("tabnew notes.txt")
vim.diagnostic.set(api.nvim_create_namespace("test"), 0, {
  { lnum = 1, col = 0, message = "not\nfound", severity = vim.diagnostic.severity.ERROR },
})
api.nvim_buf_set_lines(0, 0, 1, false, { "unsaved" })
vim.cmd("Abnormal add problems")
assert(vim.endswith(prompt(), "\n- `notes.txt:2` error: not found"), prompt())
assert(notices[#notices]:find("not saved", 1, true))

vim.cmd("Abnormal add nothing")
assert(notices[#notices]:find("cannot add nothing", 1, true))
t.equal(vim.fn.getcompletion("Abnormal add ", "cmdline"), { "place", "file", "problems" })
