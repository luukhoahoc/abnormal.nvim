local t = require("helpers")
local layout = require("abnormal.layout")
local state = require("abnormal.state")
local store = require("abnormal.store")

local api = vim.api
local notices = {}
vim.notify = function(text)
  notices[#notices + 1] = text
end
local function noticed(text)
  return table.concat(notices, "\n"):find(text, 1, true) ~= nil
end

vim.g.mapleader = " "
vim.o.columns, vim.o.lines = 200, 50
t.setup({
  layouts = {
    { name = "Review", tree = { "row", { "changes" }, { "col", { "chat" }, { "prompt", size = 6 }, size = 60 } } },
    { name = "Broken", tree = { "row", { "chat" }, { "nonsense" } } },
    { name = "Twice", tree = { "row", { "prompt" }, { "prompt" } } },
    { name = "Focus", tree = { "col", { "chat" }, { "prompt", size = 9 } } },
  },
})
local main, other = t.repository()
vim.fn.chdir(main)
vim.cmd.edit("notes.txt")
vim.cmd("setlocal number")
local first_win = api.nvim_get_current_win()

local function press(keys)
  api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
end

-- Panel names in screen order, with a number after a name that appears again.
local function panels()
  local names = {}
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    local name = vim.w[win].abnormal_panel
    if name then
      names[#names + 1] = name
    end
  end
  return table.concat(names, " ")
end

local function window(name, nth)
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].abnormal_panel == name then
      nth = (nth or 1) - 1
      if nth == 0 then
        return win
      end
    end
  end
end

local function sizes()
  local result = {}
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].abnormal_panel then
      result[#result + 1] = { vim.w[win].abnormal_panel, api.nvim_win_get_width(win), api.nvim_win_get_height(win) }
    end
  end
  return result
end

local function resize(columns, lines)
  vim.o.columns, vim.o.lines = columns, lines or 50
  vim.cmd("doautocmd VimResized")
end

-- Neovim reports resized windows from its main loop, which a test does not reach by itself.
local function settle()
  vim.cmd("doautocmd WinResized")
  vim.wait(60)
end

local view = require("abnormal.view")
local workspace = require("abnormal.workspace")
workspace.toggle()
press("<Esc>")
t.wait(function()
  return store.sessions[1].state == "idle"
end, "the first session opens")

-- Every built-in layout at three widths.
local expected = {
  { "sessions chat prompt changes", "sessions chat prompt", "chat prompt" },
  { "chat prompt", "chat prompt", "chat prompt" },
  { "code chat prompt", "code chat prompt", "chat prompt" },
  { "chat chat chat prompt", "chat chat prompt", "chat prompt" },
  { "sessions code terminal changes prompt", "code terminal changes prompt", "code terminal" },
  { "browser chat prompt", "browser chat prompt", "chat prompt" },
}
for index, by_width in ipairs(expected) do
  for column, columns in ipairs({ 200, 120, 80 }) do
    resize(columns)
    press(" j" .. index)
    t.equal(panels(), by_width[column], ("layout %d at %d columns"):format(index, columns))
  end
  resize(200)
  t.equal(panels(), by_width[1], "a wider screen brings every panel back")
end

-- Layouts from the config.
assert(noticed('layout Broken skipped: unknown panel "nonsense"'))
assert(noticed("layout Twice skipped: the panel prompt can appear only once"))
press(" j8")
t.equal(layout.current, "Review")
t.equal(panels(), "changes chat prompt")
t.equal(api.nvim_win_get_width(window("chat")), 60)
press(" j2")
t.equal(api.nvim_win_get_height(window("prompt")), 9, "a config layout replaces the built-in one with its name")
press(" j7")
assert(noticed("No saved layout yet"))
t.equal(layout.current, "Focus")

-- Open, go to and close panels.
press(" j1 jt")
t.equal(panels(), "sessions chat prompt changes terminal")
t.equal(vim.fn.getcwd(), main)
t.equal(vim.bo.buftype, "terminal")
t.equal(api.nvim_win_get_height(window("prompt")), 5)
local shell = vim.b.terminal_job_pid
press("<C-\\><C-n> jp jt")
t.equal(vim.w.abnormal_panel, "terminal", "the key goes to a panel that is open")
press("<C-\\><C-n> jt")
t.equal(panels(), "sessions chat prompt changes")
assert(vim.uv.kill(shell, 0) == 0, "the shell keeps running")
vim.wait(50)
t.equal(api.nvim_win_get_height(window("prompt")), 5, "the prompt keeps its height when a panel closes")
press(" jb")
t.equal(panels(), "sessions chat prompt browser", "the browser takes the place of the changes")
t.equal(api.nvim_win_get_width(window("sessions")), 34)

-- Coming back from another tab page keeps the width of a panel that has no fixed size.
press(" j1")
settle()
local cockpit = sizes()
vim.cmd("tabnew | redraw | tabclose")
settle()
t.equal(sizes(), cockpit)
press(" jb")

-- Moved and resized windows survive a small screen, and come back after leaving the workspace.
api.nvim_win_close(window("browser"), true)
vim.wait(50)
api.nvim_set_current_win(window("sessions"))
vim.cmd("wincmd L")
api.nvim_win_set_width(window("sessions"), 50)
api.nvim_win_set_height(window("prompt"), 12)
settle()
t.equal(panels(), "chat prompt sessions")
local mine = sizes()
resize(80, 30)
t.equal(panels(), "chat prompt")
resize(200)
t.equal(sizes(), mine)
workspace.toggle()
workspace.toggle()
t.equal(sizes(), mine)

-- A visit to another tab page, which has a tab line, changes nothing either.
t.equal(vim.o.equalalways, false)
vim.cmd("tabnew")
t.equal(vim.o.equalalways, true)
vim.cmd("redraw | tabclose")
settle()
t.equal(sizes(), mine)
vim.cmd("tabnew | redraw | tabprevious")
settle()
t.equal(sizes(), mine)
vim.cmd("$tabclose")

-- Saving, and reading it back in a new Neovim.
press(" jw")
t.equal(layout.current, "Mine")
press(" j1 j7")
t.equal(sizes(), mine)
package.loaded["abnormal.layout"] = nil
t.equal(require("abnormal.layout").all()[7].tree, layout.all()[7].tree)
package.loaded["abnormal.layout"] = layout
t.equal(vim.fn.glob(state.path() .. ".*"), "", "no temporary file is left")
vim.fn.writefile({ "not json" }, state.path())
t.equal(state.read(), {})
assert(vim.uv.fs_stat(state.path() .. ".unreadable"), "a file that cannot be read is kept")

-- Zoom shows one panel and gives the rest back.
press(" j1 jc jz")
t.equal(panels(), "chat")
press(" jz")
t.equal(panels(), "sessions chat prompt changes")
t.equal(vim.w.abnormal_panel, "chat")
press(" jz js")
t.equal(panels(), "sessions chat prompt changes")
t.equal(vim.w.abnormal_panel, "sessions")

-- Several chats: each has its own session, and the prompt follows the cursor.
press(" j4")
workspace.new_session({ cwd = other })
press("<Esc>")
t.wait(function()
  return store.sessions[2].state == "idle"
end, "the second session opens")
t.equal(vim.w[window("chat", 1)].abnormal_session, 1)
t.equal(vim.w[window("chat", 2)].abnormal_session, 2, "a new session takes the empty chat")
t.equal(vim.w[window("chat", 3)].abnormal_session, nil)
local second_prompt = api.nvim_win_get_buf(window("prompt"))
api.nvim_set_current_win(window("chat", 1))
assert(api.nvim_win_get_buf(window("prompt")) ~= second_prompt, "the prompt belongs to the chat with the cursor")
view.open_session(store.sessions[2])
t.equal(vim.w[window("chat", 1)].abnormal_session, 1, "a session on screen stays where it is")
press(" j1")
t.equal(vim.w[window("chat")].abnormal_session, 2, "one chat shows the open session")

-- The terminal follows the session.
press(" jt")
t.equal(vim.fn.getcwd(), other)
assert(vim.b.terminal_job_pid ~= shell)
press("<C-\\><C-n>")

-- A file opened from a panel lands in the code window, with the user's options.
press(" j1 jc")
vim.cmd.edit(main .. "/notes.txt")
api.nvim_win_set_cursor(0, { 2, 0 })
t.wait(function()
  return window("code") ~= nil
end, "the code window opens")
t.equal(api.nvim_get_current_win(), window("code"))
t.equal(api.nvim_win_get_cursor(0), { 2, 0 })
t.equal(vim.bo[api.nvim_win_get_buf(window("chat"))].filetype, "abnormal-chat")
t.equal(vim.wo.wrap, vim.go.wrap)

-- The statusline fits on any screen, and offers only keys that do something now.
press(" jp")
local function status()
  local text = require("abnormal.statusline").render():gsub("%%=", "")
  return api.nvim_eval_statusline(text, { maxwidth = 1000 }).str
end
assert(status():find("<CR> send", 1, true) and not status():find("answer", 1, true), status())
for _, columns in ipairs({ 200, 140, 100, 60 }) do
  vim.o.columns = columns
  assert(vim.fn.strdisplaywidth(status()) <= columns, columns .. ": " .. status())
end
vim.o.columns = 200
-- In Insert mode the keys after Space would only be typed.
local mode = vim.fn.mode
function vim.fn.mode()
  return "i"
end
assert(status():find("<Esc> Space jj actions", 1, true), status())
vim.fn.mode = mode

-- Leaving gives the old window back, and other windows do not get the style of the workspace.
workspace.toggle()
t.equal(api.nvim_get_current_win(), first_win)
t.equal({ vim.wo.number, vim.wo.winbar, vim.wo.winhighlight }, { true, "", "" })
vim.cmd("tabnew " .. main .. "/notes.txt")
t.wait(function()
  return vim.wo.winhighlight == "" and vim.wo.winbar == "" and vim.wo.statusline == vim.go.statusline
end, "a new window for the same file has the user's options")
vim.cmd.tabclose()

-- Closing every window by hand leaves the workspace too, and the next time it is whole again.
workspace.toggle()
press(" j3")
local laststatus = vim.o.laststatus
while #api.nvim_list_tabpages() > 1 do
  vim.cmd("quit")
end
assert(vim.o.laststatus ~= laststatus, "the options are back")
t.equal(api.nvim_get_current_win(), first_win)
workspace.toggle()
t.equal(panels(), "code chat prompt")
