local t = require("helpers")
local store = require("abnormal.store")

local api = vim.api
vim.o.columns, vim.o.lines = 200, 50
t.setup()
local main, other = t.repository()
vim.fn.chdir(main)

vim.cmd("vsplit | setlocal number")
local before = { wins = api.nvim_tabpage_list_wins(0), laststatus = vim.o.laststatus, showmode = vim.o.showmode, layout = vim.fn.winlayout() }

local function panels()
  local result = {}
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    -- agentic.nvim keeps a hidden floating window of its own.
    if vim.w[win].abnormal_panel then
      result[vim.w[win].abnormal_panel] = win
    end
  end
  return result
end

local function shown(panel)
  return table.concat(t.lines(api.nvim_win_get_buf(panels()[panel])), "\n")
end

local function press(keys)
  api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
end

local view = require("abnormal.view")
local workspace = require("abnormal.workspace")
workspace.toggle()
t.equal(vim.tbl_count(panels()), 4, "sessions, chat, prompt and changes are open")
t.wait(function()
  return store.sessions[1].state == "idle"
end, "a session opens with the workspace")

local function send(text)
  api.nvim_set_current_win(panels().prompt)
  api.nvim_buf_set_lines(0, 0, -1, false, { text })
  press("<CR>")
  t.equal(t.lines(0), { "" }, "the prompt is empty after sending")
end

send("edit notes.txt")
t.wait(function()
  return shown("chat"):find("wants to edit") and shown("sessions"):find("NEEDS YOU")
end, "the request shows in the chat and the sidebar")

-- Enter sends from Insert mode, and Ctrl-j makes a new line.
api.nvim_set_current_win(panels().prompt)
press("ifirst<C-j>second<Esc>")
t.equal(t.lines(0), { "first", "second" })
api.nvim_buf_set_lines(0, 0, -1, false, {})

-- The second session works while the first one waits.
workspace.new_session({ cwd = other })
press("<Esc>")
local second = store.sessions[2]
t.wait(function()
  return second.state == "idle"
end, "the second session opens")
press("isay hello from two<CR>")
t.wait(function()
  return #second.blocks > 0
end, "Enter in Insert mode sends the prompt")
t.equal(t.lines(0), { "" })
t.wait(function()
  return shown("chat"):find("hello from two")
end, "the second chat shows its answer")
assert(not shown("chat"):find("wants to edit"))

-- Back to the first one from the sidebar, then answer with a key.
api.nvim_set_current_win(panels().sessions)
vim.fn.search("edit notes")
press("<CR>")
t.equal(api.nvim_get_current_win(), panels().chat)
assert(shown("chat"):find("wants to edit"), "the request is still there")
press("1")
t.wait(function()
  return store.sessions[1].state == "done" and shown("changes"):find("added by fake%-1")
end, "the change appears in the changes panel")
t.equal(vim.fn.readfile(main .. "/notes.txt")[2], "added by fake-1")
t.equal(vim.fn.readfile(other .. "/notes.txt"), { "one", "two" })

-- A number answers from the empty prompt too, and stays a count when there is text.
send("edit notes.txt")
t.wait(function()
  return store.sessions[1].state == "waiting"
end, "the agent asks again")
api.nvim_buf_set_lines(0, 0, -1, false, { "a", "b", "c" })
press("gg2j")
t.equal(api.nvim_win_get_cursor(0)[1], 3)
api.nvim_buf_set_lines(0, 0, -1, false, { "" })
press("3")
t.wait(function()
  return store.sessions[1].state == "done"
end, "the refusal goes through")
t.equal(#vim.fn.readfile(main .. "/notes.txt"), 3, "a refused edit writes nothing")

-- Drafts belong to their session.
api.nvim_buf_set_lines(api.nvim_win_get_buf(panels().prompt), 0, -1, false, { "a draft" })
view.open_session(second)
t.equal(shown("prompt"), "")
view.open_session(store.sessions[1])
t.equal(shown("prompt"), "a draft")

-- Colours come from the colorscheme, not from the window that has the cursor.
local function side_colour()
  return api.nvim_get_hl(0, { name = "AbSide" }).bg
end
api.nvim_set_hl(0, "Normal", { fg = 0xdddddd, bg = 0x202020 })
api.nvim_set_current_win(panels().chat)
vim.cmd("doautocmd ColorScheme")
local expected = side_colour()
api.nvim_set_current_win(panels().prompt)
vim.cmd("doautocmd ColorScheme")
t.equal(side_colour(), expected)

-- Narrow screens drop the side panels.
vim.o.columns = 100
vim.cmd("doautocmd VimResized")
t.equal(vim.tbl_count(panels()), 2, "only chat and prompt stay at 100 columns")

workspace.toggle()
t.equal({ wins = api.nvim_tabpage_list_wins(0), laststatus = vim.o.laststatus, showmode = vim.o.showmode }, { wins = before.wins, laststatus = before.laststatus, showmode = before.showmode }, "leaving restores the windows and options")
t.equal(vim.fn.winlayout(), before.layout)
