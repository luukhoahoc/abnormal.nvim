local t = require("helpers")
local agents = require("abnormal.agents")
local changes = require("abnormal.changes")
local store = require("abnormal.store")
local view = require("abnormal.view")
local workspace = require("abnormal.workspace")

local api = vim.api
vim.g.mapleader = " "
vim.o.columns, vim.o.lines = 200, 50
t.setup()
local main, other = t.repository()
local old = {}
for index = 1, 30 do
  old[index] = "line " .. index
end
vim.fn.writefile(old, other .. "/long.txt")
t.git(other, "add", ".")
t.git(other, "commit", "-q", "-m", "long")
vim.fn.chdir(main)

-- Two changes in one file, one new file, and a change in the other worktree that must not show up.
local new = vim.deepcopy(old)
new[3] = "changed 3"
table.remove(new, 25)
vim.fn.writefile(new, other .. "/long.txt")
vim.fn.mkdir(other .. "/sub", "p")
vim.fn.writefile({ "first", "second" }, other .. "/sub/new.txt")
-- A line break inside an item becomes a zero byte.
vim.fn.writefile({ "a\nb" }, other .. "/image.bin")
vim.fn.writefile({ "one", "elsewhere" }, main .. "/notes.txt")

local function window(name)
  for _, win in ipairs(api.nvim_tabpage_list_wins(0)) do
    if vim.w[win].abnormal_panel == name then
      return win
    end
  end
end

local function shown(name)
  return table.concat(t.lines(api.nvim_win_get_buf(window(name))), "\n")
end

local function press(keys)
  api.nvim_feedkeys(api.nvim_replace_termcodes(keys, true, false, true), "xt", false)
end

workspace.new_session({ cwd = other })
press("<Esc>")
local session = store.sessions[1]
t.wait(function()
  return session.state == "idle" and shown("changes"):find("changed 3")
end, "the changes are listed")
assert(not shown("changes"):find("elsewhere"), "only the worktree of the session")
assert(shown("changes"):find("A sub/new.txt", 1, true) and shown("changes"):find("+first", 1, true), "new files are shown with their lines")
assert(shown("changes"):find("A image.bin", 1, true))

-- Comments go into the prompt of the session and are not sent.
local asked
local function comment(text)
  vim.ui.input = function(options, callback)
    asked = options.prompt
    callback(text)
  end
  press("c")
end
local function put_cursor_on(text)
  api.nvim_set_current_win(window("changes"))
  press("gg")
  assert(vim.fn.search("\\V" .. text) > 0, text)
end
put_cursor_on("+changed 3")
comment("why this?")
t.equal(asked, "Comment on long.txt:3: ")
put_cursor_on("-line 25")
comment("keep it")
put_cursor_on("+first")
vim.ui.input = function(options, callback)
  asked = options.prompt
  callback("good")
end
api.nvim_feedkeys("Vjc", "xt", false)
t.equal(asked, "Comment on sub/new.txt:1-2: ")
t.equal(vim.fn.mode(), "n")
put_cursor_on("M long.txt")
comment("split this file")
t.equal(shown("prompt"), table.concat({
  "- `long.txt:3`, `changed 3`: why this?",
  "- `long.txt:old 25`, the removed line `line 25`: keep it",
  "- `sub/new.txt:1-2`: good",
  "- `long.txt`: split this file",
}, "\n"))
t.equal(session.blocks, {}, "nothing is sent")
comment("")
t.equal(#t.lines(api.nvim_win_get_buf(window("prompt"))), 4, "an empty comment adds nothing")

-- Moving between changes, and opening the file.
api.nvim_set_current_win(window("changes"))
press("gg]c")
t.equal(vim.trim(api.nvim_get_current_line()), "-line 3")
press("]c")
t.equal(vim.trim(api.nvim_get_current_line()), "-line 25")
press("[c")
t.equal(vim.trim(api.nvim_get_current_line()), "-line 3")
press("j<CR>")
t.equal(api.nvim_get_current_win(), window("code"))
t.equal(vim.fs.normalize(api.nvim_buf_get_name(0)), other .. "/long.txt")
t.equal(api.nvim_get_current_line(), "changed 3")
t.equal(vim.fn.getcwd(), other)

-- A session in a folder below the worktree gets full paths, because the agent works in that folder.
workspace.new_session({ cwd = other .. "/sub" })
press("<Esc>")
local below = store.sessions[2]
t.wait(function()
  return below.state == "idle" and shown("changes"):find("changed 3")
end, "the whole worktree is shown")
put_cursor_on("+changed 3")
comment("here")
t.equal(shown("prompt"), "- `" .. other .. "/long.txt:3`, `changed 3`: here")

-- Without the plugins the user is told what is missing.
local message
vim.notify = function(text)
  message = text
end
press(" jr")
assert(message:find("Missing: review, codediff, nui.popup", 1, true), message)

-- The side by side review, with stand-ins that behave like review.nvim and codediff.nvim.
local review_cwd, setup_options, user_export
local review_config = { export = { on_export = function(text)
  user_export = text
end } }
package.preload["codediff"] = function()
  return {}
end
package.preload["nui.popup"] = package.preload["codediff"]
package.preload["review.config"] = function()
  return { get = function()
    return review_config
  end }
end
package.preload["review"] = function()
  return {
    setup = function(options)
      setup_options = options
    end,
    open = function()
      vim.cmd("tabnew")
      review_cwd = vim.fn.getcwd()
    end,
  }
end
view.open_session(session)
api.nvim_buf_set_lines(agents.prompt_buffer(session), 0, -1, false, { "my draft" })
press(" jr")
t.equal(setup_options, { export = { clipboard = false } })
t.equal(review_cwd, other)
t.equal(window("chat"), nil, "the review has its own tab")
review_config.export.on_export("1. first", {})
review_config.export.on_export("1. first\n2. second", {})
t.equal(user_export, "1. first\n2. second", "a hook of the user still runs")
vim.cmd("tabclose")
t.wait(function()
  return api.nvim_get_current_win() == window("prompt")
end, "closing the review comes back to the prompt")
t.equal(shown("prompt"), "my draft\n1. first\n2. second", "exporting again replaces the first export")
t.equal(session.blocks, {})

-- An export from a review that the workspace did not open stays out of the prompt.
vim.cmd("tabnew")
review_config.export.on_export("1. other", {})
vim.cmd("tabclose")
t.equal(shown("prompt"), "my draft\n1. first\n2. second")

-- Names that git writes in quotes or that look like the header of a diff, and a renamed file.
local names = { "with space.txt", "tiếng việt.txt", 'quo"te.txt', "tab\there.txt", "back\\101.txt", "x b/in.txt" }
vim.fn.mkdir(main .. "/x b", "p")
for _, name in ipairs(names) do
  vim.fn.writefile({ "a" }, main .. "/" .. name)
end
vim.fn.writefile({ "a", "b", "c", "d" }, main .. "/old.txt")
t.git(main, "add", ".")
t.git(main, "commit", "-q", "-m", "names")
for _, name in ipairs(names) do
  vim.fn.writefile({ "changed" }, main .. "/" .. name)
end
t.git(main, "mv", "old.txt", 'a "longer" name.txt')
vim.fn.writefile({ "new" }, main .. '/new "file".txt')
workspace.new_session({ cwd = main })
press("<Esc>")
t.wait(function()
  return shown("changes"):find('A new "file".txt', 1, true)
end, "the new file is listed")
for _, name in ipairs(names) do
  assert(shown("changes"):find("M " .. name .. "\n", 1, true), name)
end
assert(shown("changes"):find('M a "longer" name.txt', 1, true))

-- Line numbers after more than one hunk.
local files = changes.parse("diff --git a/x b/x\n@@ -1,2 +1,3 @@\n a\n+b\n c\n@@ -10 +11,0 @@\n-d\n")
t.equal(files[1].places, { { number = 1, old = false }, { number = 2, old = false }, { number = 3, old = false }, {}, { number = 10, old = true } })
