-- What git sees as changed in the worktree of a session.
local blocks = require("abnormal.blocks")
local rows = require("abnormal.rows")

local api = vim.api
local M = {}

local file_limit = 30
local new_file_bytes = 64 * 1024

local escapes = { a = "\a", b = "\b", t = "\t", n = "\n", v = "\v", f = "\f", r = "\r" }

-- Git writes a name with a quote, a tab or a backslash in quotes, and escapes these characters.
local function unquote(name)
  if not vim.startswith(name, '"') then
    return name
  end
  return (name:sub(2, -2):gsub("\\(.)([0-7]?[0-7]?)", function(first, rest)
    if first:find("[0-7]") then
      return string.char(tonumber(first .. rest, 8))
    end
    return (escapes[first] or first) .. rest
  end))
end

-- "diff --git a/<name> b/<name>" has the same name twice. Another line tells the new name of a renamed file.
local function path_in_header(line)
  local names = line:sub(#"diff --git " + 1)
  return unquote(names:sub((#names + 3) / 2)):sub(#"b/" + 1)
end

-- Splits the output of git diff into { path, added, removed, lines, places }.
-- places[index] is { number, old } for lines[index]. A removed line has its number in the old file.
function M.parse(text)
  local files, file, in_hunk = {}, nil, false
  local old_number, new_number
  for line in vim.gsplit(text, "\n", { plain = true, trimempty = true }) do
    if vim.startswith(line, "diff --git ") then
      file = { path = path_in_header(line), added = 0, removed = 0, lines = {}, places = {} }
      files[#files + 1] = file
      in_hunk = false
    elseif not in_hunk and (vim.startswith(line, "rename to ") or vim.startswith(line, "copy to ")) then
      file.path = unquote(line:match("^%a+ to (.+)$"))
    elseif vim.startswith(line, "@@") then
      in_hunk = true
      old_number, new_number = line:match("^@@ %-(%d+),?%d* %+(%d+)")
      old_number, new_number = tonumber(old_number), tonumber(new_number)
      if #file.lines > 0 then
        file.lines[#file.lines + 1] = "@"
        file.places[#file.lines] = {}
      end
    elseif in_hunk and not vim.startswith(line, "\\") then
      local sign = line:sub(1, 1)
      file.added = file.added + (sign == "+" and 1 or 0)
      file.removed = file.removed + (sign == "-" and 1 or 0)
      file.lines[#file.lines + 1] = line
      file.places[#file.lines] = { number = sign == "-" and old_number or new_number, old = sign == "-" }
      old_number = old_number + (sign ~= "+" and 1 or 0)
      new_number = new_number + (sign ~= "-" and 1 or 0)
    end
  end
  return files
end

-- A file that git does not track yet, in the same shape. Large and binary files have no lines.
local function read_new_file(folder, path)
  local file = { path = path, new = true, added = 0, removed = 0, lines = {}, places = {} }
  local full = vim.fs.joinpath(folder, path)
  local stat = vim.uv.fs_stat(full)
  local handle = stat and stat.type == "file" and stat.size <= new_file_bytes and io.open(full, "r")
  if handle then
    local text = handle:read("*a")
    handle:close()
    if not text:find("\0", 1, true) then
      for number, line in ipairs(vim.split(text, "\n", { plain = true, trimempty = true })) do
        file.lines[number] = "+" .. line
        file.places[number] = { number = number, old = false }
      end
      file.added = #file.lines
    end
  end
  return file
end

-- What each buffer line stands for: { path, number, old, text, starts_change }.
local place_at_line = {}

local function draw(buf, files)
  local shown, places = { rows.row("") }, {}
  local function add(row, place)
    shown[#shown + 1] = row
    places[#shown] = place
  end
  if #files == 0 then
    add(rows.row("  No changes in this worktree yet.", "AbDim"))
  end
  for _, file in ipairs(files) do
    local count = file.new and #file.lines == 0 and "new  " or ("+%d -%d  "):format(file.added, file.removed)
    local mark = file.new and { "  A ", "AbGreen" } or { "  M ", "AbYellow" }
    add({ segments = { mark, { file.path, "AbStrong" } }, right = { count, "AbDim" } }, { path = file.path })
  end
  for index = 1, math.min(#files, file_limit) do
    local file = files[index]
    if #file.lines > 0 then
      add(rows.row(""))
      add(rows.row("  " .. file.path, "AbDim"), { path = file.path })
      local previous = " "
      for position, row in ipairs(blocks.patch_rows(file.path, file.lines, "  ")) do
        local sign, spot = file.lines[position]:sub(1, 1), file.places[position]
        local is_change = sign == "+" or sign == "-"
        add(row, {
          path = file.path,
          number = spot.number,
          old = spot.old,
          text = file.lines[position]:sub(2),
          starts_change = is_change and previous ~= "+" and previous ~= "-",
        })
        previous = sign
      end
    end
  end
  place_at_line = places
  rows.set(buf, shown)
end

local latest = 0

function M.clear(buf)
  latest = latest + 1
  place_at_line = {}
  rows.set(buf, { rows.row("") })
end

function M.refresh(buf, session)
  latest = latest + 1
  local request = latest
  local git = { "git", "-C", session.worktree, "-c", "core.quotepath=false" }
  local function run(arguments, callback)
    vim.system(vim.list_extend(vim.deepcopy(git), arguments), { text = true }, vim.schedule_wrap(function(result)
      -- A newer request or another session has taken over the panel.
      if request == latest then
        callback(result)
      end
    end))
  end
  -- The user's git config may change prefixes, colours or the diff tool.
  local diff_command = { "diff", "HEAD", "--no-color", "--no-ext-diff", "--unified=3", "--src-prefix=a/", "--dst-prefix=b/" }
  run(diff_command, function(diff)
    if diff.code ~= 0 then
      place_at_line = {}
      rows.set(buf, { rows.row(""), rows.row("  This folder has no git history to compare with.", "AbDim") })
      return
    end
    run({ "ls-files", "-z", "--others", "--exclude-standard" }, function(others)
      local files = M.parse(diff.stdout)
      for index, path in ipairs(vim.split(others.stdout or "", "\0", { trimempty = true })) do
        files[#files + 1] = index <= file_limit and read_new_file(session.worktree, path) or { path = path, new = true, lines = {} }
      end
      draw(buf, files)
    end)
  end)
end

-- Moves the cursor to the next or previous group of changed lines.
function M.go_to_change(step)
  local line = api.nvim_win_get_cursor(0)[1] + step
  while line >= 1 and line <= api.nvim_buf_line_count(0) do
    if place_at_line[line] and place_at_line[line].starts_change then
      api.nvim_win_set_cursor(0, { line, 0 })
      return
    end
    line = line + step
  end
end

function M.place_under_cursor()
  return place_at_line[api.nvim_win_get_cursor(0)[1]]
end

-- Returns a short label for the buffer lines first to last, and a description for the agent.
-- Returns nil when they are not part of one file. folder goes before the path in the description.
function M.describe(first, last, folder)
  local start, stop = place_at_line[first], place_at_line[last]
  if not start or not stop or start.path ~= stop.path then
    return nil
  elseif not start.number or not stop.number then
    return start.path, ("`%s%s`"):format(folder, start.path)
  end
  local function number(place)
    return (place.old and "old " or "") .. place.number
  end
  if first == last then
    local label = ("%s:%s"):format(start.path, number(start))
    local removed = start.old and "the removed line " or ""
    return label, ("`%s%s`, %s`%s`"):format(folder, label, removed, vim.trim(start.text))
  end
  local label = ("%s:%s-%s"):format(start.path, number(start), number(stop))
  return label, ("`%s%s`"):format(folder, label)
end

return M
