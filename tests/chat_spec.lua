local t = require("helpers")
local chat = require("abnormal.chat")
local store = require("abnormal.store")

local api = vim.api
local session = store.add_session({ agent = "omp", cwd = "/work/demo", project = "demo", branch = "main" })
local shown = chat.new(session)
store.subscribe(function(_, index)
  if #session.blocks > 0 then
    shown:mark(index or #session.blocks)
  end
end)
local win = api.nvim_get_current_win()
api.nvim_win_set_buf(win, shown.buf)

local function text()
  shown:flush()
  return t.lines(shown.buf)
end

local function highlight_at(pattern)
  local lines = t.lines(shown.buf)
  for line, content in ipairs(lines) do
    local column = content:find(pattern, 1, true)
    if column then
      return vim.tbl_map(function(mark)
        return mark[4].hl_group
      end, vim.tbl_filter(function(mark)
        return mark[3] <= column - 1 and (mark[4].end_col > column - 1 or mark[4].end_row > line - 1)
      end, api.nvim_buf_get_extmarks(shown.buf, -1, { line - 1, 0 }, { line - 1, -1 }, { details = true })))
    end
  end
end

store.add_text(session, "user", "Fix the login")
store.begin_turn(session)
store.append(session, "text", "Look at `login()`:\n```lua\nlocal x")
store.append(session, "text", " = 1\n```\nDone")
t.equal(vim.list_slice(text(), 1, 10), { "", "", "  ❯ Fix the login", "", "", "  Look at login():", "", "    local x = 1", "", "  Done" })
assert(vim.list_contains(highlight_at("login()"), "AbInlineCode"))
assert(vim.list_contains(highlight_at("local x"), "AbCode"))

-- The colours of a language arrive after the text, so the first use never blocks typing.
local loaded = false
require("abnormal.syntax").on_load(function()
  loaded = true
end)
assert(not vim.list_contains(highlight_at("local x"), "@keyword.lua"))
t.wait(function()
  return loaded
end, "the language loads")
shown:mark_uncoloured()
text()
assert(vim.list_contains(highlight_at("local x"), "@keyword.lua"), vim.inspect(highlight_at("local x")))

-- Drawing one block must not take colours from the block above it.
local function coloured_lines(highlight)
  return #vim.tbl_filter(function(mark)
    return mark[4].hl_group == highlight and mark[4].end_row > mark[2]
  end, api.nvim_buf_get_extmarks(shown.buf, -1, 0, -1, { details = true }))
end
t.equal(coloured_lines("AbUser"), 3)
shown:mark(2)
shown:flush("+")
t.equal(coloured_lines("AbUser"), 3)

-- A command that waits for an answer is only on its card, and a step with details keeps its distance from the next.
store.tool(session, "asked", { tool = "execute", title = "make" })
store.ask(session, "asked", { { optionId = "1", kind = "allow_once", name = "" } })
assert(table.concat(text(), "\n"):find("  Done\n\n\n  omp wants to run\n  $ make\n", 1, true), table.concat(text(), "\n"))
store.answered(session, store.pending(session)[1], false)
store.tool(session, "asked", { status = "failed", output = { "no rule" } })
store.tool(session, "after", { tool = "search", title = "rule", status = "completed" })
assert(table.concat(text(), "\n"):find("    no rule\n\n  search  rule", 1, true), table.concat(text(), "\n"))

-- Wrapped lines of a list start below its text, and names of files stay in one piece.
do
  local list = chat.new(store.add_session({ agent = "omp", cwd = "/", project = "demo", blocks = { { kind = "text", lines = { "- " .. ("word "):rep(9) .. "src/login.test.js" } } } }))
  list:mark(1)
  list:flush()
  local float = api.nvim_open_win(list.buf, false, { relative = "editor", row = 0, col = 0, width = 52, height = 9 })
  local breakat = vim.o.breakat
  vim.o.breakat = " "
  require("abnormal.windows").show(float, list.buf, "chat")
  local column = t.lines(list.buf)[2]:find("src/", 1, true)
  vim.cmd.redraw()
  local first, wrapped = vim.fn.screenpos(float, 2, 5), vim.fn.screenpos(float, 2, column)
  t.equal({ wrapped.row, wrapped.col }, { first.row + 1, first.col })
  vim.o.breakat = breakat
  api.nvim_win_close(float, true)
end

-- A tool is one row, whatever happens to it.
store.tool(session, "run", { tool = "execute", title = "pnpm test\n--run", status = "in_progress" })
local before = #text()
store.tool(session, "run", { status = "completed", output = { "a", "b" } })
t.equal(#text(), before)
assert(vim.list_contains(t.lines(shown.buf), "  run     pnpm test …"))

-- An edit shows its diff while it waits for an answer.
store.tool(session, "edit", { tool = "edit", path = "/work/demo/src/login.js", edits = { { path = "src/login.js", old = { "a" }, new = { "a", "b" } } } })
store.ask(session, "edit", { { optionId = "1", kind = "allow_once", name = "" }, { optionId = "2", kind = "reject_once", name = "" } })
local lines = table.concat(text(), "\n")
assert(lines:find("  edit    src/login.js\n     a\n    +b\n\n  omp wants to edit\n  src/login.js\n\n   1  Allow once    3  Reject", 1, true), lines)
assert(vim.list_contains(highlight_at("+b"), "AbAdd"))
store.answered(session, store.pending(session)[1], false)
store.tool(session, "edit", { status = "completed" })
assert(not table.concat(text(), "\n"):find("wants to edit"))

-- Every file in one call is named, in the row, above its part of the diff, and on the card.
store.tool(session, "two", { tool = "edit", path = "a.js", edits = {
  { path = "a.js", old = { "a" }, new = { "a", "b" } },
  { path = "/work/demo/b.js", old = { "c" }, new = {} },
} })
store.ask(session, "two", { { optionId = "1", kind = "allow_once", name = "" } })
lines = table.concat(text(), "\n")
assert(lines:find("  edit    a.js, b.js\n    a.js\n     a\n    +b\n    b.js\n    -c\n\n  omp wants to edit\n  a.js\n  b.js\n", 1, true), lines)
store.answered(session, store.pending(session)[1], false)

-- Colours land on the right line of a change deep inside a file.
local long, changed = {}, {}
for line = 1, 3000 do
  long[line], changed[line] = "value = " .. line, "value = " .. line
end
changed[2000] = "local other = 1"
store.tool(session, "long", { tool = "edit", path = "a.lua", status = "completed", edits = { { path = "a.lua", old = long, new = changed } } })
text()
assert(vim.list_contains(highlight_at("local other"), "@keyword.lua"))

-- An edit in an unknown form is shown as it is.
store.tool(session, "odd", { tool = "edit", title = "edit", input = { "*** Begin Patch" } })
assert(vim.list_contains(text(), "    *** Begin Patch"))

-- A long chat: every update stays under 16 ms and the reader keeps their place.
store.finish_turn(session)
for turn = 1, 100 do
  store.add_text(session, "user", "Turn " .. turn)
  store.append(session, "text", ("A line with `code` and **bold** text\n"):rep(14) .. "end")
  store.tool(session, "tool" .. turn, { tool = "edit", path = "a.lua", status = "completed", edits = { { path = "a.lua", old = { "local a = 1" }, new = { "local a = 2" } } } })
end
assert(#text() > 2000, "the chat has more than 2000 lines")

api.nvim_win_set_cursor(win, { 500, 0 })
api.nvim_win_call(win, function()
  vim.cmd("normal! zt")
end)
local view, line_text = vim.fn.winsaveview(), api.nvim_get_current_line()
store.begin_turn(session)
local slowest, total = 0, 0
local updates = 400
for index = 1, updates do
  store.append(session, "text", index % 8 == 0 and "word\n" or "word ")
  -- Processor time, so that a busy machine does not fail the test.
  local start = os.clock()
  shown:flush()
  local spent = (os.clock() - start) * 1000
  slowest, total = math.max(slowest, spent), total + spent
end
print(("%d lines, %d updates: mean %.2f ms, slowest %.2f ms"):format(api.nvim_buf_line_count(shown.buf), updates, total / updates, slowest))
assert(slowest < 16, "an update took " .. slowest .. " ms")
t.equal(vim.fn.winsaveview(), view, "the view does not move")

-- Even when a block above the cursor changes its height, the same text stays under the cursor.
session.blocks[2].lines = { "short" }
session.blocks[2].markdown = nil
shown:mark(2)
shown:flush()
t.equal(api.nvim_get_current_line(), line_text)

-- At the end, the view follows new text.
vim.cmd("normal! G")
store.append(session, "text", "\nlast\nlines")
shown:flush()
t.equal(api.nvim_win_get_cursor(win)[1], api.nvim_buf_line_count(shown.buf))
