-- Interactive wireframe with sample data. No agent, plugin or project file is touched.
-- The browser panel is the exception: it opens wireframe-page.html in a real headless browser.
-- Run: nvim -u docs/work/abnormal/wireframe.lua
-- Every action has a key. The mouse is switched off on purpose.

local api = vim.api
local here = vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2)))
local browser = dofile(here .. "/wireframe-browser.lua")
vim.g.mapleader = " "
vim.o.termguicolors = true
vim.o.mouse = ""
vim.o.laststatus = 3
vim.o.showmode = false
vim.o.showtabline = 0
vim.o.equalalways = false
vim.o.splitright = true
vim.o.splitbelow = true
vim.o.swapfile = false
vim.o.shortmess = vim.o.shortmess .. "IF"
vim.opt.fillchars = { vert = " ", horiz = " ", horizup = " ", horizdown = " ", vertleft = " ", vertright = " ", verthoriz = " ", eob = " " }
vim.opt.runtimepath:append(vim.fn.stdpath("data") .. "/lazy/kanagawa.nvim")
vim.cmd("syntax enable")
pcall(vim.cmd.colorscheme, "kanagawa")

-- Colours come from the active colorscheme ---------------------------------

local function color(group, key, fallback)
  return api.nvim_get_hl(0, { name = group, link = false })[key] or fallback
end

local function blend(from, to, amount)
  local result = 0
  for _, shift in ipairs({ 16, 8, 0 }) do
    local a = bit.band(bit.rshift(from, shift), 255)
    local b = bit.band(bit.rshift(to, shift), 255)
    result = result + bit.lshift(math.floor(a + (b - a) * amount + 0.5), shift)
  end
  return result
end

local bg = color("Normal", "bg", 0x1f1f28)
local fg = color("Normal", "fg", 0xdcd7ba)
local blue = color("Function", "fg", 0x7e9cd8)
local green = color("String", "fg", 0x98bb6c)
local yellow = color("DiagnosticWarn", "fg", 0xff9e3b)
local violet = color("Keyword", "fg", 0x957fb8)
local red = color("DiagnosticError", "fg", 0xe82424)
local side = blend(bg, 0x000000, 0.28)
local raised = blend(bg, fg, 0.06)

local groups = {
  AwSide = { bg = side, fg = fg },
  AwRaised = { bg = raised, fg = fg },
  AwDim = { fg = blend(bg, fg, 0.55) },
  AwStrong = { fg = fg, bold = true },
  AwBlue = { fg = blue },
  AwGreen = { fg = green },
  AwYellow = { fg = yellow },
  AwRed = { fg = red },
  AwUser = { bg = blend(bg, blue, 0.16) },
  AwCard = { bg = blend(bg, yellow, 0.13) },
  AwAdd = { bg = blend(bg, green, 0.17) },
  AwDelete = { bg = blend(bg, red, 0.17) },
  AwSelected = { bg = blend(side, blue, 0.32) },
  AwKey = { bg = yellow, fg = side, bold = true },
  AwBar = { bg = blue, fg = side, bold = true },
  AwBarNC = { bg = blend(bg, fg, 0.1), fg = blend(bg, fg, 0.65) },
  AwStatus = { bg = side, fg = blend(bg, fg, 0.65) },
  AwStatusMode = { bg = violet, fg = side, bold = true },
  AwStatusKey = { bg = side, fg = fg, bold = true },
  AwStatusWait = { bg = side, fg = yellow, bold = true },
  AwStatusWork = { bg = side, fg = blue },
}
for name, value in pairs(groups) do
  api.nvim_set_hl(0, name, value)
end
api.nvim_set_hl(0, "StatusLine", { link = "AwStatus" })
api.nvim_set_hl(0, "WinSeparator", { fg = side, bg = side })

-- Sample data ---------------------------------------------------------------

local sessions = {
  login = {
    title = "Login guard", project = "shop-web", branch = "main", agent = "omp", age = "now",
    state = "waiting", usage = "36k / 1M",
    chat = {
      { "user", "Throw a clear error when the user is missing, and cover it with a test." },
      { "text", "login() passes the result of findUser() straight to createSession(), so a missing user fails later with an unrelated message. I will stop it at the source." },
      { "tool", "read", "src/login.js", "42 lines" },
      { "tool", "search", "findUser", "4 files" },
      { "tool", "edit", "src/login.js", "+3 -1" },
      { "diff", { " const user = await findUser(input.email)", "-return createSession(user)", "+if (!user) {", "+  throw new UserNotFound(input.email)", "+}", "+return createSession(user)" } },
      { "tool", "edit", "test/login.test.js", "+14" },
      { "text", "The guard is in place. I want to run the login tests before I finish." },
      { "ask", "pnpm test login" },
    },
  },
  dark = {
    title = "Dark mode", project = "shop-web", branch = "dark-mode", agent = "claude", age = "38s",
    state = "working", usage = "81k / 1M",
    chat = {
      { "user", "Add a dark theme with a toggle in the header. Follow the system setting by default." },
      { "text", "The colours are already CSS variables, so the theme can be one extra block plus a small toggle." },
      { "tool", "read", "6 files", "812 lines" },
      { "tool", "edit", "src/theme.css", "+42" },
      { "tool", "edit", "src/Header.tsx", "+18 -2" },
      { "busy", "Checking contrast on the product page" },
    },
  },
  api = {
    title = "Slow orders query", project = "api-server", branch = "orders-index", agent = "codex", age = "4m",
    state = "working", usage = "120k / 400k",
    chat = {
      { "user", "GET /orders takes 3 seconds for large shops. Find out why." },
      { "tool", "run", "EXPLAIN ANALYZE orders", "exit 0" },
      { "text", "The query scans the whole orders table, because the index starts with created_at while the filter uses shop_id." },
      { "busy", "Measuring with an index on (shop_id, created_at)" },
    },
  },
  docs = {
    title = "Rewrite README", project = "shop-web", branch = "docs", agent = "codex", age = "12m",
    state = "done", usage = "22k / 400k",
    chat = {
      { "user", "Rewrite the README for new contributors." },
      { "tool", "edit", "README.md", "+61 -118" },
      { "text", "Done. Setup is now one command, and the architecture notes moved to docs/." },
    },
  },
}
local order = { "login", "dark", "api", "docs" }

local changes = {
  { "src/login.js", "+3 -1" },
  { "test/login.test.js", "+14" },
}
local diff = {
  " export async function login(input) {",
  "   const user = await findUser(input.email)",
  "-  return createSession(user)",
  "+  if (!user) {",
  "+    throw new UserNotFound(input.email)",
  "+  }",
  "+  return createSession(user)",
  " }",
}
local code = {
  'import { findUser } from "./users.js"', 'import { createSession } from "./session.js"', 'import { UserNotFound } from "./errors.js"', "",
  "export async function login(input) {", "  const user = await findUser(input.email)", "  if (!user) {",
  "    throw new UserNotFound(input.email)", "  }", "  return createSession(user)", "}",
}

local states = {
  waiting = { icon = "●", hl = "AwYellow", title = "NEEDS YOU" },
  working = { icon = "⠋", hl = "AwBlue", title = "WORKING" },
  done = { icon = "✓", hl = "AwGreen", title = "DONE" },
}

local current = "login"
local group_by_project = false
local layout_index = 1
local spinner = 1
local frames = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }

-- Rendering -----------------------------------------------------------------

local ns = api.nvim_create_namespace("abnormal_wireframe")
local buffers = {}

local function buffer(name)
  if not buffers[name] then
    local buf = api.nvim_create_buf(false, true)
    vim.bo[buf].bufhidden = "hide"
    buffers[name] = buf
  end
  return buffers[name]
end

-- A row is { segments = { { text, hl }, ... }, line = hl, right = { text, hl } }.
local function render(name, rows)
  local buf = buffer(name)
  local lines = {}
  for index, row in ipairs(rows) do
    lines[index] = table.concat(vim.tbl_map(function(segment) return segment[1] end, row.segments))
  end
  vim.bo[buf].modifiable = true
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
  api.nvim_buf_clear_namespace(buf, ns, 0, -1)
  for index, row in ipairs(rows) do
    local column = 0
    for _, segment in ipairs(row.segments) do
      if segment[2] then
        api.nvim_buf_set_extmark(buf, ns, index - 1, column, { end_col = column + #segment[1], hl_group = segment[2] })
      end
      column = column + #segment[1]
    end
    if row.line then
      api.nvim_buf_set_extmark(buf, ns, index - 1, 0, { end_row = index, hl_group = row.line, hl_eol = true, priority = 10 })
    end
    if row.right then
      api.nvim_buf_set_extmark(buf, ns, index - 1, 0, { virt_text = { row.right }, virt_text_pos = "right_align", hl_mode = "combine" })
    end
  end
end

local function row(text, hl, line, right)
  return { segments = { { text, hl } }, line = line, right = right }
end

local session_rows = {}

local function state_icon(session)
  return session.state == "working" and frames[spinner] or states[session.state].icon
end

local function render_sessions()
  local rows = { row("") }
  session_rows = {}
  local function add_group(title, hl, matches)
    local ids = vim.tbl_filter(function(id) return matches(sessions[id]) end, order)
    if #ids == 0 then
      return
    end
    rows[#rows + 1] = row("  " .. title, hl)
    for _, id in ipairs(ids) do
      local session = sessions[id]
      local selected = id == current and "AwSelected" or nil
      rows[#rows + 1] = {
        segments = { { "  " .. state_icon(session) .. " ", states[session.state].hl }, { session.title, "AwStrong" } },
        line = selected,
        right = { session.age .. "  ", "AwDim" },
      }
      session_rows[#rows] = id
      local place = group_by_project and session.branch or session.project .. "/" .. session.branch
      rows[#rows + 1] = row("    " .. session.agent .. "  " .. place, "AwDim", selected)
      session_rows[#rows] = id
    end
    rows[#rows + 1] = row("")
  end
  if group_by_project then
    for _, project in ipairs({ "shop-web", "api-server" }) do
      add_group(project, "AwStrong", function(session) return session.project == project end)
    end
  else
    for _, state in ipairs({ "waiting", "working", "done" }) do
      add_group(states[state].title, states[state].hl, function(session) return session.state == state end)
    end
  end
  render("sessions", rows)
end

local keywords = { const = true, await = true, async = true, export = true, ["function"] = true, ["return"] = true, ["if"] = true, throw = true, new = true }

local function diff_row(line, indent)
  local kinds = { ["+"] = "AwAdd", ["-"] = "AwDelete" }
  local segments = { { indent } }
  for word, rest in line:gmatch("([%w_]*)([^%w_]*)") do
    local hl = keywords[word] and "Keyword" or rest:sub(1, 1) == "(" and "Function" or nil
    segments[#segments + 1] = { word, hl }
    segments[#segments + 1] = { rest, "AwDim" }
  end
  return { segments = segments, line = kinds[line:sub(1, 1)] }
end

local function render_chat(id)
  local session = sessions[id]
  local rows = { row("") }
  local function add(item)
    rows[#rows + 1] = item
  end
  for index, block in ipairs(session.chat) do
    local kind, value = block[1], block[2]
    local previous = session.chat[index - 1]
    if previous and not (kind == "tool" and previous[1] == "tool") and kind ~= "diff" then
      add(row(""))
    end
    if kind == "user" then
      add(row("", nil, "AwUser"))
      add({ segments = { { "  ❯ ", "AwBlue" }, { value, "AwStrong" } }, line = "AwUser" })
      add(row("", nil, "AwUser"))
    elseif kind == "text" then
      add(row("  " .. value))
    elseif kind == "tool" then
      add({ segments = { { ("  %-8s"):format(value), "AwBlue" }, { block[3] } }, right = { block[4] .. "  ", "AwDim" } })
    elseif kind == "diff" then
      for _, line in ipairs(value) do
        add(diff_row(line, "    "))
      end
    elseif kind == "busy" then
      add({ segments = { { "  " .. frames[spinner] .. " ", "AwBlue" }, { value, "AwDim" } } })
    elseif kind == "ask" then
      add(row("", nil, "AwCard"))
      add({ segments = { { "  " .. session.agent .. " wants to run", "AwYellow" } }, line = "AwCard" })
      add({ segments = { { "  $ " .. value, "AwStrong" } }, line = "AwCard" })
      add(row("", nil, "AwCard"))
      add({
        segments = { { "  " }, { " 1 ", "AwKey" }, { " Allow once   " }, { " 2 ", "AwKey" }, { " Always allow   " }, { " 3 ", "AwKey" }, { " Reject" } },
        line = "AwCard",
      })
      add(row("", nil, "AwCard"))
    end
  end
  add(row(""))
  render("chat:" .. id, rows)
end

local function render_changes()
  local rows = { row("") }
  if current ~= "login" then
    rows[#rows + 1] = row("  Sample diff exists for Login guard only.", "AwDim")
  else
    for _, file in ipairs(changes) do
      rows[#rows + 1] = { segments = { { "  M ", "AwYellow" }, { file[1], "AwStrong" } }, right = { file[2] .. "  ", "AwDim" } }
    end
    rows[#rows + 1] = row("")
    rows[#rows + 1] = row("  src/login.js", "AwDim")
    for _, line in ipairs(diff) do
      rows[#rows + 1] = diff_row(line, "  ")
    end
  end
  render("changes", rows)
end

local function render_all()
  render_sessions()
  for _, id in ipairs(order) do
    render_chat(id)
  end
  render_changes()
  local prompt = buffer("prompt")
  local empty = api.nvim_buf_line_count(prompt) == 1 and api.nvim_buf_get_lines(prompt, 0, 1, false)[1] == ""
  api.nvim_buf_clear_namespace(prompt, ns, 0, -1)
  if empty then
    api.nvim_buf_set_extmark(prompt, ns, 0, 0, { virt_text = { { "Message " .. sessions[current].agent, "AwDim" } }, virt_text_pos = "overlay" })
  end
end

render("code", vim.tbl_map(function(line) return row(line) end, code))
vim.bo[buffer("code")].syntax = "javascript"
render("terminal", {
  row(""), row("  ~/shop-web  main", "AwBlue"), row("  $ pnpm dev"), row("  ready on http://localhost:3000", "AwGreen"), row("  $"),
})
render("blank", { row("") })
buffer("prompt")

-- Panels and layouts --------------------------------------------------------

local panels = {
  sessions = { title = "Sessions", bg = "AwSide", hints = "<CR> open  n new  w worktree  s group" },
  chat = { title = "Chat", bg = "Normal", hints = "i write  1 2 3 answer  [[ ]] turns" },
  prompt = { title = "Prompt", bg = "AwRaised", hints = "<CR> send  Space jc chat" },
  changes = { title = "Changes", bg = "AwSide", hints = "c comment  ]c [c hunks" },
  code = { title = "src/login.js", bg = "Normal", hints = "normal Neovim buffer" },
  terminal = { title = "Terminal", bg = "AwSide", hints = "keeps running when hidden" },
  browser = { title = "Browser", bg = "AwSide", hints = "a note  <C-v> area  f click  o open" },
  blank = { title = "", bg = "Normal", hints = "" },
}

-- A layout is plain data, so a user can write one in their config.
-- size: a number of cells, or a share of the parent when it is below 1.
-- min: hide the panel when the screen has fewer columns than this.
local layouts = {
  { name = "Cockpit", tree = { "row", { "sessions", size = 34, min = 120 }, { "col", { "chat" }, { "prompt", size = 5 } }, { "changes", size = 0.33, min = 150 } } },
  { name = "Focus", tree = { "row", { "blank", size = 0.2, min = 120 }, { "col", { "chat" }, { "prompt", size = 5 } }, { "blank", size = 0.2, min = 120 } } },
  { name = "Pair", tree = { "row", { "code", min = 100 }, { "col", { "chat" }, { "prompt", size = 5 }, size = 0.45 } } },
  { name = "Watch", tree = { "col", { "row", { "chat", session = "login" }, { "chat", session = "dark", min = 100 }, { "chat", session = "api", min = 150 } }, { "prompt", size = 5 } } },
  { name = "Build", tree = { "row", { "sessions", size = 30, min = 150 }, { "col", { "code" }, { "terminal", size = 0.3 } }, { "col", { "changes" }, { "prompt", size = 5 }, size = 0.4, min = 110 } } },
  { name = "Web", tree = { "row", { "browser", min = 100 }, { "col", { "chat" }, { "prompt", size = 7 }, size = 0.4 } } },
}

local function escape(text)
  return (text:gsub("%%", "%%%%"))
end

local function decorate(win)
  local name = vim.w[win].panel
  local panel = panels[name]
  if not panel then
    return
  end
  vim.wo[win].winhighlight = ("Normal:%s,EndOfBuffer:%s,CursorLine:AwSelected,WinBar:AwBar,WinBarNC:AwBarNC"):format(panel.bg, panel.bg)
  local session = sessions[vim.w[win].session or current]
  local bar = " " .. panel.title
  if name == "chat" then
    bar = (" %s %s%%=%s  %s "):format(state_icon(session), escape(session.title), session.agent, session.branch)
  elseif name == "prompt" then
    bar = (" To %s%%=%s  %s  %s "):format(escape(session.title), session.agent, session.agent == "omp" and "asks first" or "own rules", session.usage)
  elseif name == "browser" then
    bar = (" Browser  %s%%=%s "):format(escape(vim.fs.basename(browser.url)), #browser.notes > 0 and #browser.notes .. (#browser.notes == 1 and " note" or " notes") or "")
  elseif name == "changes" then
    bar = (" Changes%%=%s "):format(session.branch)
  end
  vim.wo[win].winbar = name == "blank" and "" or bar
end

local function setup_window(win, name, session)
  api.nvim_win_set_buf(win, buffer(name == "chat" and "chat:" .. (session or current) or name))
  vim.w[win].panel = name
  vim.w[win].session = session
  local options = { number = name == "code", relativenumber = false, signcolumn = "no", foldcolumn = "0", wrap = true, linebreak = true, breakindent = true, cursorline = false, list = false, statuscolumn = name == "prompt" and "  " or "" }
  for option, value in pairs(options) do
    vim.wo[win][option] = value
  end
  vim.wo[win].winfixwidth = name == "sessions"
  vim.wo[win].winfixheight = name == "prompt"
  decorate(win)
end

local function find_window(name)
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].panel == name then
      return win
    end
  end
end

local function visible_children(node)
  local children = {}
  for index = 2, #node do
    if vim.o.columns >= (node[index].min or 0) then
      children[#children + 1] = node[index]
    end
  end
  return children
end

local function is_branch(node)
  return node[1] == "row" or node[1] == "col"
end

local function build(node, win)
  if not is_branch(node) then
    setup_window(win, node[1], node.session)
    return
  end
  local children = visible_children(node)
  local horizontal = node[1] == "row"
  local get = horizontal and api.nvim_win_get_width or api.nvim_win_get_height
  local set = horizontal and api.nvim_win_set_width or api.nvim_win_set_height
  local total = get(win)
  local fixed, flexible = 0, 0
  for _, child in ipairs(children) do
    if child.size then
      fixed = fixed + (child.size < 1 and math.floor(total * child.size) or child.size)
    else
      flexible = flexible + 1
    end
  end
  local share = math.floor((total - fixed - #children + 1) / math.max(flexible, 1))
  local wins = { win }
  for index = 2, #children do
    wins[index] = api.nvim_open_win(buffer("blank"), false, { split = horizontal and "right" or "below", win = wins[index - 1] })
  end
  for index = 1, #children - 1 do
    local size = children[index].size
    set(wins[index], size and (size < 1 and math.floor(total * size) or size) or share)
  end
  for index, child in ipairs(children) do
    build(child, wins[index])
  end
end

-- The workspace replaces Normal mode. Other modes keep the names Vim users know.
local mode_names = { i = "INSERT", v = "VISUAL", V = "VISUAL LINE", ["\22"] = "VISUAL BLOCK", c = "COMMAND", t = "TERMINAL" }

local function update_status()
  local waiting, working = 0, 0
  for _, session in pairs(sessions) do
    waiting = waiting + (session.state == "waiting" and 1 or 0)
    working = working + (session.state == "working" and 1 or 0)
  end
  local wide = vim.o.columns >= 140
  local host = vim.env.HERDR_ENV and "in herdr" or vim.env.TMUX and "in tmux" or "not in tmux or herdr"
  local panel = panels[vim.w.panel or "blank"]
  vim.o.statusline = ("%%#AwStatusMode# -- %s -- %%#AwStatusKey# %s %%#AwStatus# %s  %%#AwStatusWait#%s %%#AwStatusWork#%s%%#AwStatus#%%=%s   %%#AwStatusKey#Space jj%%#AwStatus# all actions %s"):format(
    mode_names[vim.fn.mode()] or "ABNORMAL", layouts[layout_index].name, wide and host or "", waiting > 0 and "● " .. waiting .. " needs you" or "", working > 0 and frames[spinner] .. " " .. working .. " working" or "", wide and panel.hints or "", wide and " %#AwStatusKey#g?%#AwStatus# keys " or "")
end

local function refresh()
  render_all()
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    decorate(win)
    if vim.w[win].panel == "sessions" then
      vim.wo[win].cursorline = win == api.nvim_get_current_win()
    end
  end
  update_status()
end

local function select_current_session()
  local win = find_window("sessions")
  for line, id in pairs(session_rows) do
    if win and id == current and session_rows[line - 1] ~= id then
      api.nvim_win_set_cursor(win, { line, 0 })
    end
  end
end

local function focus(name)
  local win = find_window(name)
  if win then
    api.nvim_set_current_win(win)
  end
  return win
end

local function scroll_chats()
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].panel == "chat" then
      api.nvim_win_call(win, function() vim.cmd("normal! Gzb") end)
    end
  end
end

local function apply_layout(index)
  if not layouts[index] then
    return
  end
  layout_index = index
  vim.cmd("silent! only")
  local win = api.nvim_get_current_win()
  vim.wo[win].winbar = ""
  build(layouts[index].tree, win)
  refresh()
  scroll_chats()
  select_current_session()
  if not focus("chat") then
    focus("prompt")
  end
end

-- Turns the windows on screen back into layout data.
local function capture_layout()
  local function convert(node)
    if node[1] == "leaf" then
      return { vim.w[node[2]].panel, session = vim.w[node[2]].session }, api.nvim_win_get_width(node[2]), api.nvim_win_get_height(node[2])
    end
    local tree, children, width, height = { node[1] }, {}, 0, 0
    for _, child in ipairs(node[2]) do
      local item, child_width, child_height = convert(child)
      children[#children + 1] = { item, child_width, child_height }
      width = node[1] == "row" and width + child_width or math.max(width, child_width)
      height = node[1] == "col" and height + child_height or math.max(height, child_height)
    end
    for position, child in ipairs(children) do
      if position < #children then
        child[1].size = node[1] == "row" and child[2] / width or child[3] / height
      end
      tree[#tree + 1] = child[1]
    end
    return tree, width, height
  end
  return (convert(vim.fn.winlayout()))
end

-- Actions -------------------------------------------------------------------

local function open_session(id)
  current = id
  local win = find_window("chat")
  if win and not vim.w[win].session then
    api.nvim_win_set_buf(win, buffer("chat:" .. id))
  end
  refresh()
  scroll_chats()
  select_current_session()
  focus("chat")
end

local places = {
  sessions = { split = "left", size = 34 },
  -- Side by side these two leave no room for the chat, so opening one closes the other.
  changes = { split = "right", size = 0.33, replaces = "browser" },
  code = { split = "right", size = 0.45 },
  browser = { split = "right", size = 0.5, replaces = "changes" },
  terminal = { split = "below", size = 0.3 },
}

-- One key per panel: open it, focus it, or close it when it already has focus.
local function toggle_panel(name)
  local win = find_window(name)
  if win == api.nvim_get_current_win() and #api.nvim_tabpage_list_wins(0) > 1 then
    api.nvim_win_close(win, true)
  elseif win then
    api.nvim_set_current_win(win)
  elseif places[name] then
    local place = places[name]
    local vertical = place.split ~= "below"
    local total = vertical and vim.o.columns or vim.o.lines
    local size = place.size < 1 and math.floor(total * place.size) or place.size
    local new = api.nvim_open_win(buffer(name), true, { split = place.split, win = -1, [vertical and "width" or "height"] = size })
    setup_window(new, name)
    local replaced = place.replaces and find_window(place.replaces)
    if replaced then
      api.nvim_win_close(replaced, true)
      api.nvim_win_set_width(new, size)
    end
    local prompt = find_window("prompt")
    if prompt then
      api.nvim_win_set_height(prompt, 5)
    end
  end
  refresh()
  if name == "sessions" then
    select_current_session()
  end
end

local zoomed
local function zoom()
  if zoomed then
    local tree = zoomed
    zoomed = nil
    local name = vim.w.panel
    vim.cmd("silent! only")
    build(tree, api.nvim_get_current_win())
    refresh()
    focus(name)
  else
    zoomed = capture_layout()
    vim.cmd("silent! only")
    update_status()
  end
end

local function next_waiting()
  for _, id in ipairs(order) do
    if sessions[id].state == "waiting" then
      return open_session(id)
    end
  end
  vim.notify("Nothing needs you")
end

local function answer(choice)
  local session = sessions[vim.w.session or current]
  local last = session.chat[#session.chat]
  if last[1] ~= "ask" then
    return
  end
  table.remove(session.chat)
  if choice == 3 then
    table.insert(session.chat, { "text", "Rejected. The command did not run." })
  else
    table.insert(session.chat, { "tool", "run", last[2], "exit 0" })
    table.insert(session.chat, { "text", "All 6 login tests pass. The change is ready for you to review." })
  end
  session.state = "done"
  refresh()
  scroll_chats()
end

local function send_prompt()
  local buf = buffer("prompt")
  local text = vim.trim(table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), " "))
  if text == "" then
    return
  end
  api.nvim_buf_set_lines(buf, 0, -1, false, {})
  local session = sessions[current]
  table.insert(session.chat, { "user", text })
  table.insert(session.chat, { "busy", "Working" })
  session.state = "working"
  refresh()
  scroll_chats()
  vim.defer_fn(function()
    session.chat[#session.chat] = { "text", "This is a wireframe, so no agent received that." }
    session.state = "done"
    refresh()
    scroll_chats()
  end, 1800)
end

local function add_to_prompt(line)
  local buf = buffer("prompt")
  local lines = vim.tbl_filter(function(item) return item ~= "" end, api.nvim_buf_get_lines(buf, 0, -1, false))
  lines[#lines + 1] = line
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  refresh()
end

local function comment_on_diff()
  local line = vim.trim(api.nvim_get_current_line():gsub("^%s*[+-]", ""))
  vim.ui.input({ prompt = "Comment: " }, function(comment)
    if comment and comment ~= "" then
      add_to_prompt(("@src/login.js `%s` %s"):format(line, comment))
      if not focus("prompt") then
        vim.notify("Added to the prompt")
      end
    end
  end)
end

local function new_session(kind)
  vim.notify(("Wireframe: this would start a session in %s"):format(kind))
end

local function save_layout()
  layouts[7] = { name = "Mine", tree = capture_layout() }
  layout_index = 7
  update_status()
  vim.notify("Saved as layout 7")
end

local function float(buf, title, width, height, row_offset, enter)
  local win = api.nvim_open_win(buf, enter, {
    relative = "editor", width = width, height = height, style = "minimal", border = "solid",
    row = math.max(1, math.floor(vim.o.lines * 0.18)) + row_offset, col = math.floor((vim.o.columns - width) / 2), title = title,
  })
  vim.wo[win].winhighlight = "Normal:AwRaised,FloatBorder:AwRaised,FloatTitle:AwBar,CursorLine:AwSelected"
  return win
end

local actions
local function palette()
  local items = {}
  for _, id in ipairs(order) do
    local session = sessions[id]
    items[#items + 1] = { icon = state_icon(session), hl = states[session.state].hl, text = session.title, detail = session.project .. "/" .. session.branch, run = function() open_session(id) end }
  end
  for _, action in ipairs(vim.list_slice(actions, 2)) do
    items[#items + 1] = { icon = " ", text = action[3], detail = "Space j" .. action[1], run = action[2] }
  end
  local width = math.min(74, vim.o.columns - 6)
  local input, list = api.nvim_create_buf(false, true), api.nvim_create_buf(false, true)
  buffers.palette = list
  local list_win = float(list, "", width, 14, 3, false)
  local input_win = float(input, " Go to ", width, 1, 0, true)
  vim.wo[list_win].cursorline = true
  vim.bo[input].bufhidden, vim.bo[list].bufhidden = "wipe", "wipe"
  local shown = {}
  local function update()
    local query = api.nvim_buf_get_lines(input, 0, 1, false)[1] or ""
    shown = query == "" and items or vim.fn.matchfuzzy(items, query, { key = "text" })
    render("palette", vim.tbl_map(function(item)
      return { segments = { { " " .. item.icon .. " ", item.hl }, { item.text } }, right = { item.detail .. " ", "AwDim" } }
    end, shown))
    api.nvim_win_set_height(list_win, math.max(1, math.min(#shown, vim.o.lines - 14)))
    api.nvim_win_set_cursor(list_win, { 1, 0 })
  end
  local function close()
    vim.cmd.stopinsert()
    buffers.palette = nil
    pcall(api.nvim_win_close, input_win, true)
    pcall(api.nvim_win_close, list_win, true)
  end
  local function move(step)
    return function()
      local line = api.nvim_win_get_cursor(list_win)[1] + step
      api.nvim_win_set_cursor(list_win, { math.max(1, math.min(line, math.max(#shown, 1))), 0 })
    end
  end
  for _, key in ipairs({ "<C-n>", "<Down>", "<C-j>" }) do vim.keymap.set("i", key, move(1), { buffer = input }) end
  for _, key in ipairs({ "<C-p>", "<Up>", "<C-k>" }) do vim.keymap.set("i", key, move(-1), { buffer = input }) end
  vim.keymap.set({ "i", "n" }, "<Esc>", close, { buffer = input })
  vim.keymap.set({ "i", "n" }, "<CR>", function()
    local item = shown[api.nvim_win_get_cursor(list_win)[1]]
    close()
    if item then
      vim.schedule(item.run)
    end
  end, { buffer = input })
  api.nvim_create_autocmd("TextChangedI", { buffer = input, callback = update })
  update()
  vim.cmd.startinsert()
end

local function show_keys()
  local rows = { row("") }
  for _, action in ipairs(actions) do
    rows[#rows + 1] = { segments = { { "  Space j" .. action[1], "AwBlue" }, { ("%s%s"):format((" "):rep(4 - #action[1]), action[3]) } } }
  end
  rows[#rows + 1] = row("")
  rows[#rows + 1] = row("  Ctrl-h j k l   move between panels", "AwDim")
  rows[#rows + 1] = row("  Ctrl-w H J K L move the panel itself", "AwDim")
  rows[#rows + 1] = row("  Ctrl-w < > + - resize", "AwDim")
  render("keys", rows)
  local win = float(buffer("keys"), " Keys ", math.min(60, vim.o.columns - 6), math.min(#rows + 1, vim.o.lines - 8), 0, true)
  for _, key in ipairs({ "q", "<Esc>" }) do
    vim.keymap.set("n", key, function() pcall(api.nvim_win_close, win, true) end, { buffer = buffer("keys") })
  end
end

actions = {
  { "j", palette, "Go to a session or action" },
  { "n", next_waiting, "Next session that needs you" },
  { "s", function() toggle_panel("sessions") end, "Sessions panel" },
  { "c", function() focus("chat") end, "Chat" },
  { "p", function() focus("prompt") end, "Prompt" },
  { "d", function() toggle_panel("changes") end, "Changes panel" },
  { "e", function() toggle_panel("code") end, "Code panel" },
  { "t", function() toggle_panel("terminal") end, "Terminal panel" },
  { "b", function() toggle_panel("browser") end, "Browser panel" },
  { "z", zoom, "Zoom this panel, and back" },
  { "l", function() apply_layout(layout_index % #layouts + 1) end, "Next layout" },
  { "1", function() apply_layout(1) end, "Layout Cockpit" },
  { "2", function() apply_layout(2) end, "Layout Focus" },
  { "3", function() apply_layout(3) end, "Layout Pair" },
  { "4", function() apply_layout(4) end, "Layout Watch" },
  { "5", function() apply_layout(5) end, "Layout Build" },
  { "6", function() apply_layout(6) end, "Layout Web" },
  { "7", function() apply_layout(7) end, "Layout saved by you" },
  { "w", save_layout, "Save this arrangement as layout 7" },
}
for _, action in ipairs(actions) do
  vim.keymap.set("n", "<leader>j" .. action[1], action[2], { desc = action[3] })
end
for _, key in ipairs({ "h", "j", "k", "l" }) do
  vim.keymap.set("n", "<C-" .. key .. ">", "<C-w>" .. key)
end
vim.keymap.set("n", "g?", show_keys)

local function map(name, key, action)
  vim.keymap.set("n", key, action, { buffer = buffer(name), nowait = true })
end
map("sessions", "<CR>", function()
  local line = api.nvim_win_get_cursor(0)[1]
  local id
  for distance = 0, api.nvim_buf_line_count(0) do
    id = id or session_rows[line - distance] or session_rows[line + distance]
  end
  if id then
    open_session(id)
  end
end)
map("sessions", "s", function() group_by_project = not group_by_project; refresh() end)
map("sessions", "n", function() new_session("this project") end)
map("sessions", "w", function() new_session("a new worktree") end)
map("changes", "c", comment_on_diff)
map("changes", "]c", function() vim.fn.search("^  [+-]", "W") end)
map("changes", "[c", function() vim.fn.search("^  [+-]", "bW") end)
map("browser", "a", browser.annotate)
map("browser", "f", browser.act)
map("browser", "x", browser.clear_notes)
map("browser", "r", function() browser.run("reload") end)
map("browser", "J", function() browser.run("scroll", "down", "300") end)
map("browser", "K", function() browser.run("scroll", "up", "300") end)
map("browser", "H", function() browser.run("back") end)
map("browser", "L", function() browser.run("forward") end)
map("browser", "y", function()
  vim.fn.setreg("+", browser.command)
  vim.fn.setreg('"', browser.command)
  vim.notify("Copied the command that lets an agent use this page")
end)
map("browser", "o", function()
  vim.ui.input({ prompt = "Open: ", default = browser.url }, function(url)
    if url and url ~= "" then
      browser.open(url)
    end
  end)
end)
vim.keymap.set("x", "a", browser.annotate_area, { buffer = buffer("browser"), nowait = true })
map("prompt", "<CR>", send_prompt)
vim.keymap.set("i", "<C-s>", function() vim.cmd.stopinsert(); send_prompt() end, { buffer = buffer("prompt") })
for _, id in ipairs(order) do
  local name = "chat:" .. id
  for choice = 1, 3 do
    map(name, tostring(choice), function() answer(choice) end)
  end
  map(name, "i", function() if focus("prompt") then vim.cmd.startinsert() end end)
  map(name, "]]", function() vim.fn.search("^  ❯", "W") end)
  map(name, "[[", function() vim.fn.search("^  ❯", "bW") end)
end

-- Browser -------------------------------------------------------------------

browser.buf = buffer("browser")
browser.on_change = refresh
browser.on_note = add_to_prompt
render("browser", { row(""), row("  Checking the terminal...", "AwDim") })

api.nvim_create_autocmd({ "BufWinEnter", "WinResized" }, {
  callback = function() vim.schedule(browser.fit) end,
})
api.nvim_create_autocmd("VimLeavePre", { callback = browser.close })
vim.uv.new_timer():start(1000, 500, vim.schedule_wrap(function() browser.refresh() end))

local function start_browser()
  browser.detect(function(supported)
    if not supported then
      return render("browser", { row(""), row("  This terminal cannot show images.", "AwStrong"), row("  Use Ghostty or kitty. In tmux, set allow-passthrough on.", "AwDim") })
    end
    if vim.fn.executable("agent-browser") == 0 then
      return render("browser", { row(""), row("  agent-browser is not installed.", "AwStrong") })
    end
    if browser.url == "" then
      return browser.open("file://" .. here .. "/wireframe-page.html")
    end
    browser.fit(true)
  end)
end
-- Runs again when Neovim is attached from another terminal.
api.nvim_create_autocmd("UIEnter", { callback = function() vim.schedule(start_browser) end })
-- tmux and herdr keep Neovim attached, so a new terminal window only shows up as a focus change.
api.nvim_create_autocmd("FocusGained", { callback = function() browser.refresh(true) end })

-- Events --------------------------------------------------------------------

api.nvim_create_autocmd("WinEnter", {
  callback = function()
    if vim.w.session and vim.w.session ~= current then
      current = vim.w.session
      refresh()
    end
    update_status()
  end,
})
api.nvim_create_autocmd("ModeChanged", {
  callback = function()
    update_status()
    vim.cmd.redrawstatus()
  end,
})
api.nvim_create_autocmd("VimResized", { callback = function() apply_layout(layout_index) end })
api.nvim_create_autocmd("VimEnter", { callback = function() vim.schedule(function() apply_layout(1) end) end })

vim.uv.new_timer():start(400, 120, vim.schedule_wrap(function()
  spinner = spinner % #frames + 1
  -- Redrawing while the user types a command or picks from the palette would steal the cursor.
  if vim.fn.mode() == "n" and not buffers.palette then
    local view = {}
    for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
      view[win] = api.nvim_win_call(win, vim.fn.winsaveview)
    end
    refresh()
    for win, saved in pairs(view) do
      api.nvim_win_call(win, function() vim.fn.winrestview(saved) end)
    end
  end
end))
