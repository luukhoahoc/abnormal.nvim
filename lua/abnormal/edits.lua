-- Turns what agents send for a file edit into { path, old = lines, new = lines }.
local M = {}

local function split(text)
  local lines = vim.split((text:gsub("\r\n", "\n")), "\n", { plain = true })
  if lines[#lines] == "" then
    lines[#lines] = nil
  end
  return lines
end

-- omp describes an edit as text:
--   @@:open <path>, then pairs of @@:find and one of @@:rep, @@:repn, @@:before, @@:after.
-- Returns nil for anything else, so the caller can show the original text.
function M.parse_omp(input)
  local edits, path, section, find = {}, nil, nil, nil
  local content = {}

  local function finish_section()
    if section == "find" then
      find = content
    elseif section then
      local new = content
      if section == "before" then
        new = vim.list_extend(vim.list_slice(content), find)
      elseif section == "after" then
        new = vim.list_extend(vim.list_slice(find), content)
      end
      edits[#edits + 1] = { path = path, old = find, new = new }
      find = nil
    end
    content = {}
  end

  for _, line in ipairs(split(input)) do
    local header = line:match("^@@:(%w+)")
    if header == "open" then
      finish_section()
      section, path = nil, line:match("^@@:open%s+(.+)$")
    elseif header == "find" and path then
      finish_section()
      section = "find"
    elseif vim.list_contains({ "rep", "repn", "before", "after" }, header) and section == "find" then
      finish_section()
      section = header
    elseif header then
      return nil
    elseif section then
      -- omp escapes source lines that look like a header.
      content[#content + 1] = (line:gsub("^\\@@:", "@@:"))
    elseif vim.trim(line) ~= "" then
      return nil
    end
  end
  if section == "find" then
    return nil
  end
  finish_section()
  return #edits > 0 and edits or nil
end

local function read_lines(path, cwd)
  local full = vim.startswith(path, "/") and path or vim.fs.joinpath(cwd, path)
  local file = io.open(full, "rb")
  if not file then
    return {}
  end
  local text = file:read("*a")
  file:close()
  return split(text)
end

-- agentic.nvim splits "a\n" into { "a", "" }.
local function without_last_blank(lines)
  lines = lines or {}
  return lines[#lines] == "" and vim.list_slice(lines, 1, #lines - 1) or lines
end

-- call is a tool call from agentic.nvim: either it has diffs, or its body is the raw input as JSON.
-- cwd is nil for a call from long ago, because the file on disk is no longer the one from before the edit.
function M.from_call(call, cwd)
  if call.diffs and #call.diffs > 0 then
    return vim.tbl_map(function(diff)
      return { path = diff.path or call.file_path or "", old = without_last_blank(diff.old), new = without_last_blank(diff.new) }
    end, call.diffs)
  end
  if not call.body or call.status ~= "pending" then
    return nil
  end
  local ok, input = pcall(vim.json.decode, table.concat(call.body, "\n"))
  if not ok or type(input) ~= "table" then
    return nil
  end
  if type(input.input) == "string" then
    return M.parse_omp(input.input)
  end
  if type(input.path) == "string" and type(input.content) == "string" then
    return { { path = input.path, old = cwd and read_lines(input.path, cwd) or {}, new = split(input.content) } }
  end
end

-- Lines to show for one edit: { sign = " " | "+" | "-" | "@", old = number, new = number }.
function M.diff(edit)
  local old, new = table.concat(edit.old, "\n") .. "\n", table.concat(edit.new, "\n") .. "\n"
  local hunks = vim.text.diff(#edit.old > 0 and old or "", #edit.new > 0 and new or "", { result_type = "indices" })
  local context = 2
  local lines, added, removed = {}, 0, 0
  local next_old, next_new = 1, 1

  local function add_context(last_old)
    while next_old <= last_old do
      lines[#lines + 1] = { sign = " ", old = next_old, new = next_new }
      next_old, next_new = next_old + 1, next_new + 1
    end
  end

  for index, hunk in ipairs(hunks) do
    local old_start, old_count, new_start, new_count = unpack(hunk)
    -- With a count of 0 the start is the line before the change.
    old_start = old_count == 0 and old_start + 1 or old_start
    new_start = new_count == 0 and new_start + 1 or new_start
    if index > 1 then
      add_context(math.min(next_old + context - 1, old_start - 1))
    end
    local first = math.max(next_old, old_start - context)
    if first > next_old and index > 1 then
      lines[#lines + 1] = { sign = "@" }
    end
    next_new = next_new + first - next_old
    next_old = first
    add_context(old_start - 1)
    for line = old_start, old_start + old_count - 1 do
      lines[#lines + 1] = { sign = "-", old = line }
    end
    for line = new_start, new_start + new_count - 1 do
      lines[#lines + 1] = { sign = "+", new = line }
    end
    next_old, next_new = old_start + old_count, new_start + new_count
    added, removed = added + new_count, removed + old_count
  end
  if #hunks > 0 then
    add_context(math.min(next_old + context - 1, #edit.old))
  end
  return lines, added, removed
end

return M
