local t = require("helpers")
local store = require("abnormal.store")
local terminal = require("abnormal.terminal")
local view = require("abnormal.view")
local workspace = require("abnormal.workspace")

local api = vim.api
vim.g.mapleader = " "
vim.o.columns, vim.o.lines = 200, 50
vim.o.shell = "/bin/sh"
vim.env.PS1 = "$ "
t.setup()
local main, other = t.repository()
vim.fn.chdir(main)

local function press(keys)
  api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
end

local function window()
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].abnormal_panel == "terminal" then
      return win
    end
  end
end

local function run(folder, command)
  vim.api.nvim_chan_send(vim.b[terminal.buffer(folder)].terminal_job_id, command .. "\n")
end

local function has(folder, text)
  t.wait(function()
    return table.concat(t.lines(terminal.buffer(folder)), "\n"):find(text, 1, true) ~= nil
  end, "the terminal shows " .. text)
end

workspace.toggle()
press("<Esc>")
workspace.new_session({ cwd = other })
press("<Esc>")
local first, second = unpack(store.sessions)

-- The shell starts in the worktree of the session.
press(" jt")
run(other, "echo in-$(basename $(pwd))")
has(other, "in-demo-other")

-- It goes on while its window is closed, also when the whole workspace is.
run(other, "sleep 0.3; echo finished > later.txt")
press("<C-\\><C-n> jt")
t.equal(window(), nil)
workspace.toggle()
t.wait(function()
  return vim.uv.fs_stat(other .. "/later.txt") ~= nil
end, "the command finishes out of sight")
workspace.toggle()

-- Each worktree has its own, and coming back shows the old one.
press(" jt")
local shell = vim.b.terminal_job_pid
press("<C-\\><C-n>")
view.open_session(first)
run(main, "echo in-$(basename $(pwd))")
has(main, "in-demo")
assert(vim.b[api.nvim_win_get_buf(window())].terminal_job_pid ~= shell)
view.open_session(second)
t.equal(vim.b[api.nvim_win_get_buf(window())].terminal_job_pid, shell)

-- After exit the panel closes, and the key starts a new shell.
run(other, "exit")
t.wait(function()
  return window() == nil
end, "the panel closes with the shell")
press(" jt")
assert(vim.b.terminal_job_pid ~= shell)
press("<C-\\><C-n>")
