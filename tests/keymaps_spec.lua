local t = require("helpers")
local store = require("abnormal.store")

local api = vim.api
vim.g.mapleader = " "
vim.o.mouse = ""
vim.o.columns, vim.o.lines = 200, 50
vim.keymap.set("n", "<leader>jz", "<Cmd>let g:mine = 1<CR>", { desc = "mine" })
vim.cmd("runtime plugin/abnormal.lua")
t.setup()
vim.fn.chdir((t.repository()))

local function press(keys)
  api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
end

-- The keys work as they are typed, without a mouse.
press(" jo")
press("<Esc>")
local actions = require("abnormal.actions")
local layout = require("abnormal.layout")
t.wait(function()
  return store.sessions[1].state == "idle"
end, "the session opens")

local function window(name)
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].abnormal_panel == name then
      return win
    end
  end
end

local function find_window(filetype)
  for _, win in ipairs(api.nvim_list_wins()) do
    if vim.bo[api.nvim_win_get_buf(win)].filetype == filetype then
      return win
    end
  end
end

-- A key of the user is left alone, and the action is still there as a command.
t.equal(vim.fn.maparg(" jz", "n", false, true).desc, "mine")
api.nvim_set_current_win(window("chat"))
vim.cmd("Abnormal zoom")
t.equal(window("prompt"), nil)
vim.cmd("Abnormal zoom")
assert(window("prompt"))
t.equal(vim.fn.getcompletion("Abnormal zo", "cmdline"), { "zoom" })

-- Every action has a key that nobody else uses, and is in the palette and the list of keys.
local used = {}
for _, action in ipairs(actions.global) do
  assert(not used[action.key], "used twice: " .. action.key)
  used[action.key] = true
end
press(" jj")
local palette = table.concat(t.lines(api.nvim_win_get_buf(find_window("abnormal-palette"))), "\n")
press("<Esc>")
t.equal(find_window("abnormal-palette"), nil, "Esc closes the palette")
press("g?")
local help = table.concat(t.lines(0), "\n")
press("q")
t.equal(find_window("abnormal-keys"), nil)
for _, action in ipairs(actions.global) do
  local text = actions.text(action)
  if text then
    assert(action.id == "palette" or palette:find(text, 1, true), "not in the palette: " .. text)
    assert(help:find(text, 1, true), "not in the list of keys: " .. text)
    if action.key ~= "z" then
      assert(vim.fn.maparg(" j" .. action.key, "n") ~= "" or vim.fn.maparg(" j" .. action.key, "n", false, true).callback, "no key: " .. text)
      assert(help:find("Space j" .. action.key, 1, true), text)
    end
  end
end
assert(help:find(":Abnormal zoom", 1, true), "an action without its key shows its command")
t.equal(vim.fn.maparg(" jd", "n", false, true).desc, "Changes panel", "which-key can say what a key does")
t.equal(vim.fn.maparg(" j8", "n"), "", "a layout that does not exist has no key")

-- Keys of the panels, and none that tmux or herdr usually takes.
local function buffer_keys(buf)
  local keys = {}
  for _, map in ipairs(api.nvim_buf_get_keymap(buf, "n")) do
    keys[map.lhs:upper()] = true
  end
  return keys
end
for _, panel in ipairs(actions.panel_order) do
  if window(panel) then
    local keys = buffer_keys(api.nvim_win_get_buf(window(panel)))
    assert(keys["G?"], panel)
    for _, action in ipairs(actions.panels[panel]) do
      if action.run then
        assert(keys[action.key:upper()], panel .. " has no key " .. action.key)
        assert(palette:find(action.text, 1, true), "not in the palette: " .. action.text)
      end
    end
  end
end
for _, mode in ipairs({ "n", "i", "x" }) do
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    for _, map in ipairs(window("chat") and api.nvim_buf_get_keymap(api.nvim_win_get_buf(win), mode) or {}) do
      local lhs = map.lhs:upper()
      assert(not lhs:find("<M-", 1, true) and lhs ~= "<C-B>" and lhs ~= "<C-A>" and lhs ~= "<C-SPACE>", "taken by a multiplexer: " .. map.lhs)
    end
  end
end

-- The palette filters while typing and runs the choice.
local function choose(text)
  press(" jj")
  api.nvim_buf_set_lines(0, 0, -1, false, { text })
  vim.cmd("doautocmd TextChangedI")
  press("<CR>")
  vim.wait(30)
end
choose("layout focus")
t.equal(layout.current, "Focus")
choose("open or leave")
t.equal(window("chat"), nil, "the workspace is closed")
vim.notify = function() end
press(" js")
t.equal(window("chat"), nil, "panel keys do nothing outside the workspace")
choose("new session")
t.equal(#store.sessions, 1, "a session title or an action, whichever fits best")
assert(window("chat"), "the session opens the workspace")

-- Every panel is text to move in, search and copy, and it cannot be changed by accident.
assert(require("abnormal.agents").send(store.sessions[1], "say needle in the chat"))
t.wait(function()
  return store.sessions[1].state == "done"
end, "the answer arrives")
vim.wait(100)
api.nvim_set_current_win(window("chat"))
press("gg/needle in the<CR>yiw")
t.equal(vim.fn.getreg('"'), "needle")
press("gg3j")
t.equal(api.nvim_win_get_cursor(0)[1], 4, "a number is a count when there is no question")
t.equal(vim.bo.modifiable, false)
assert(require("abnormal.agents").send(store.sessions[1], "run ls"))
t.wait(function()
  return store.sessions[1].state == "waiting"
end, "the agent asks")
press("gg1")
t.wait(function()
  return store.sessions[1].state == "done"
end, "the number answers")
press("1j")
t.equal(api.nvim_win_get_cursor(0)[1], 2, "an answer pressed twice does not start a count")
