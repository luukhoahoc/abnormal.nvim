-- The browser panel with a fake agent-browser and a fake terminal.
local t = require("helpers")
local browser = require("abnormal.browser")
local workspace = require("abnormal.workspace")

local api = vim.api
vim.g.mapleader = " "
vim.o.columns, vim.o.lines = 200, 50
vim.o.termguicolors = true
t.setup()
local fake = vim.fn.getcwd() .. "/tests/fake_browser.py"
local main = t.repository()
vim.fn.chdir(main)

-- The real agent-browser may be installed, and the panel must not find it.
local folder = vim.fn.tempname()
vim.fn.mkdir(folder .. "/bin", "p")
vim.env.FAKE_BROWSER = folder
for _, name in ipairs({ "git", "ps", "sh", "env" }) do
  vim.uv.fs_symlink(vim.fn.exepath(name), folder .. "/bin/" .. name)
end
-- python3 may be a wrapper that needs the real PATH.
local python = vim.trim(vim.fn.system({ "python3", "-c", "import sys; print(sys.executable)" }))
vim.uv.fs_symlink(python, folder .. "/bin/python3")
vim.env.PATH = folder .. "/bin"
vim.env.TMUX_PANE = nil

-- What the panel sent to the terminal: the images, and the numbers of those that are not deleted yet.
local shows_images, in_tmux = false, false
local images, alive, data = {}, {}, ""
local function answer(sequence)
  vim.schedule(function()
    api.nvim_exec_autocmds("TermResponse", { data = { sequence = sequence } })
  end)
end
function api.nvim_ui_send(sequence)
  if vim.startswith(sequence, "\27Ptmux;") then
    assert(in_tmux)
    sequence = sequence:sub(8, -3):gsub("\27\27", "\27")
  end
  if sequence == "\27[>q" then
    answer("\27P>|" .. (in_tmux and "tmux 3.8" or "ghostty 1.4"))
  elseif sequence:find("a=q", 1, true) then
    if shows_images then
      answer("\27_Gi=4242;OK")
    end
  elseif sequence:find("a=d", 1, true) then
    alive[sequence:match("i=(%d+)")] = nil
  elseif vim.startswith(sequence, "\27_G") then
    local id = sequence:match("a=T.*,i=(%d+)")
    if id then
      alive[id] = true
      data = ""
    end
    data = data .. sequence:match(";(.*)\27\\$")
    if sequence:find("m=0", 1, true) then
      images[#images + 1] = vim.json.decode(vim.base64.decode(data))
    end
  end
end

local function window(name)
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].abnormal_panel == name then
      return win
    end
  end
end

local function panel_lines()
  return t.lines(api.nvim_win_get_buf(window("browser")))
end

local function press(keys)
  api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
end

local function press_in_browser(keys)
  api.nvim_set_current_win(window("browser"))
  press(keys)
end

local function wait_for_text(text)
  t.wait(function()
    return table.concat(panel_lines(), "\n"):find(text, 1, true)
  end, "the panel says: " .. text)
end

-- Waits until the newest image has this value.
local function wait_for_page(field, value)
  t.wait(function()
    return images[#images] and vim.deep_equal(images[#images][field], value)
  end, ("the image shows %s = %s"):format(field, vim.inspect(value)))
end

local function log()
  return vim.fn.readfile(folder .. "/log")
end

local messages, input = {}, nil
function vim.notify(message)
  messages[#messages + 1] = message
end
function vim.ui.input(_, done)
  done(input)
end

local function open(address)
  input = address
  press_in_browser("o")
  t.wait(function()
    return not browser.loading
  end, address .. " opens")
end

-- Until everything that is on its way has arrived.
local function settle()
  vim.wait(700)
end

-- Uses the page the way an agent does.
local function as_agent(command)
  assert(vim.system({ "sh", "-c", browser.command() .. " --json " .. command }):wait().code == 0)
end

-- Each thing that is missing is named, and the rest of the workspace goes on.
workspace.toggle()
press("<Esc>")
press(" j6")
wait_for_text("agent-browser is not installed")
vim.uv.fs_symlink(fake, folder .. "/bin/agent-browser")
vim.o.termguicolors = false
press_in_browser("r")
wait_for_text("needs all colours")
vim.o.termguicolors = true
press_in_browser("r")
wait_for_text("Checking the terminal")
wait_for_text("cannot show images")
t.equal(images, {})
assert(window("chat") and window("prompt"))
shows_images = true
press_in_browser("r")
wait_for_text("Press o to open one")
t.equal(vim.fn.filereadable(folder .. "/log"), 0, "no browser starts before there is a page")

-- A browser that does not start says why.
vim.fn.writefile({}, folder .. "/broken")
open("3000")
wait_for_text("Chrome not found")
t.equal(browser.url, "")
vim.fn.delete(folder .. "/broken")
vim.fn.delete(folder .. "/log")

-- The page gets the size of the panel, and the image fills it.
open("notes.txt")
t.wait(function()
  return #images > 0
end, "the page is drawn")
t.equal(browser.url, "file://" .. main .. "/notes.txt")
local width, height = api.nvim_win_get_width(window("browser")), api.nvim_win_get_height(window("browser")) - 1
t.equal(log(), { "open", ("set viewport %d %d 1"):format(width * 10, height * 20), "open " .. browser.url })
t.equal({ #panel_lines(), vim.fn.strdisplaywidth(panel_lines()[1]) }, { height, width })

-- There is nothing before the first page.
press_in_browser("H")
t.wait(function()
  return messages[#messages] == "This is the first page"
end, "going back stops at the first page")
settle()
t.equal({ browser.url, #panel_lines() }, { "file://" .. main .. "/notes.txt", height })

local addresses = {
  { "3000", "http://localhost:3000" },
  { ":3000/a", "http://localhost:3000/a" },
  { "localhost:5173/x", "http://localhost:5173/x" },
  { "127.0.0.1:8000", "http://127.0.0.1:8000" },
  { "example.com/a:b", "https://example.com/a:b" },
  { "http://example.com", "http://example.com" },
}
for _, address in ipairs(addresses) do
  open(address[1])
  t.equal(browser.url, address[2])
end
open("localhost:3000")
t.wait(function()
  return vim.wo[window("browser")].winbar:find("localhost:3000", 1, true)
end, "the bar shows the address")

-- Every key acts on the page, and the panel shows the result.
press_in_browser("J")
t.wait(function()
  return images[#images].scroll > 0
end, "the page scrolls")
press_in_browser("K")
wait_for_page("scroll", 0)

-- Presses a key that labels the elements, then a label. Returns { line, label, column } of every element.
local function pick(key, label)
  local getcharstr = vim.fn.getcharstr
  local marks
  vim.fn.getcharstr = function()
    marks = api.nvim_buf_get_extmarks(0, api.nvim_get_namespaces().abnormal_browser_hints, 0, -1, { details = true })
    return label
  end
  press_in_browser(key)
  t.wait(function()
    return marks ~= nil
  end, "the elements get their labels")
  vim.fn.getcharstr = getcharstr
  return vim.tbl_map(function(mark)
    return { mark[2], mark[4].virt_text[1][1], mark[4].virt_text_win_col }
  end, marks)
end
input = "me@example.com"
t.equal(pick("f", "a"), { { 5, " a ", 1 }, { 10, " s ", 1 } }, "only what is in view and can be used gets a label")
wait_for_page("text", "me@example.com")
pick("f", "s")
wait_for_page("done", { "click @e3" })
press_in_browser("<CR>")
wait_for_page("done", { "click @e3", "press Enter" })
press_in_browser("r")
wait_for_page("done", { "click @e3", "press Enter", "reload" })
press_in_browser("H")
t.wait(function()
  return browser.url ~= "http://localhost:3000"
end, "the page before is back")
press_in_browser("L")
t.wait(function()
  return browser.url == "http://localhost:3000"
end, "and the one after it")
press_in_browser("y")
t.equal(vim.fn.getreg('"'), browser.command())

-- A page that changes by itself, or that an agent changes, is on screen at once.
settle()
local count = #images
settle()
t.equal(#images, count, "a page that stays the same is not sent again")
as_agent("fill @e2 changed")
local started = vim.uv.now()
wait_for_page("text", "changed")
assert(vim.uv.now() - started < 300, "it took " .. vim.uv.now() - started .. " ms")
local long_text = ("long "):rep(20000)
vim.system({ folder .. "/bin/agent-browser", "--session", "any", "fill", "@e2", long_text }):wait()
wait_for_page("text", long_text)

-- A page is on screen while it is still loading.
vim.fn.writefile({}, folder .. "/loading")
input = "localhost:3000/slow"
press_in_browser("o")
t.wait(function()
  return vim.list_contains(images[#images].history, "http://localhost:3000/slow")
end, "the page is drawn before it has loaded")
assert(browser.loading)
vim.fn.delete(folder .. "/loading")
t.wait(function()
  return not browser.loading
end, "the page has loaded")

-- An agent can open another tab.
as_agent("tab new http://localhost:3000/tab")
wait_for_page("tab", "two")
t.equal(browser.url, "http://localhost:3000/tab")

-- An address that cannot be reached is named, and the panel goes on.
open("unreachable.test")
assert(messages[#messages]:find("ERR_CONNECTION_REFUSED"), messages[#messages])
t.equal(browser.url, "https://unreachable.test")
open("localhost:3000")

-- The page follows the size of the panel.
vim.wait(700)
vim.cmd("vertical resize -20")
-- Neovim reports resized windows from its main loop, which a test does not reach by itself.
vim.cmd("doautocmd WinResized")
t.wait(function()
  return vim.fn.strdisplaywidth(panel_lines()[1]) == width - 20 and vim.startswith(log()[#log()], "set viewport " .. (width - 20) * 10)
end, "the page gets the new size")

-- A hidden panel draws nothing, and shows the page of now when it is back.
press(" j1")
vim.wait(700)
count = #images
as_agent("fill @e2 hidden")
vim.wait(700)
t.equal(#images, count, "nothing is drawn while the panel is closed")
press(" jb")
wait_for_page("text", "hidden")
vim.wait(700)
t.equal(vim.tbl_count(alive), 1, "old images are deleted")

-- Attached again from a terminal inside tmux.
api.nvim_exec_autocmds("UILeave", {})
as_agent("fill @e2 away")
count = #images
vim.wait(700)
t.equal(#images, count, "nothing is drawn without a terminal")
in_tmux = true
api.nvim_exec_autocmds("UIEnter", {})
wait_for_page("text", "away")

-- tmux gets a new terminal without a word to Neovim.
local function attach(client)
  vim.fn.writefile({ client }, folder .. "/clients.new")
  vim.uv.fs_rename(folder .. "/clients.new", folder .. "/clients")
end
attach("/dev/pts/1 100")
vim.fn.writefile({ "#!/bin/sh", "while read -r line; do echo \"$line\"; done < \"$FAKE_BROWSER/clients\"" }, folder .. "/bin/tmux")
vim.uv.fs_chmod(folder .. "/bin/tmux", 493)
vim.env.TMUX_PANE = "%1"
settle()
count = #images
settle()
t.equal(#images, count)
attach("/dev/pts/1 200")
t.wait(function()
  return #images > count
end, "the new terminal gets the page")

-- A browser that crashed starts again with an empty page. The address is kept.
settle()
vim.fn.delete(folder .. "/page.json")
wait_for_text("The browser has no page now")
t.equal(browser.url, "http://localhost:3000")
press_in_browser("r")
wait_for_page("history", { "about:blank", "http://localhost:3000" })
t.equal(#panel_lines(), api.nvim_win_get_height(window("browser")) - 1)

-- agent-browser can disappear, for example during an update.
settle()
vim.uv.fs_rename(folder .. "/bin/agent-browser", folder .. "/away")
vim.v.errmsg = ""
t.wait(function()
  return messages[#messages]:find("not installed any more", 1, true)
end, "the user is told")
press_in_browser("J")
t.equal(vim.v.errmsg, "")
vim.uv.fs_rename(folder .. "/away", folder .. "/bin/agent-browser")
count = #images
press_in_browser("r")
t.wait(function()
  return #images > count
end, "the page is back")

-- Neovim may end while a page is still opening.
vim.fn.writefile({}, folder .. "/slow")
settle()
browser.open("localhost:4000", main)
browser.close()
t.equal(log()[#log()], "close")
vim.wait(700)
t.equal(vim.fn.filereadable(folder .. "/page.json"), 0, "nothing starts the browser again")
