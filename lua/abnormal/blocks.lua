-- Turns one block of a session into rows.
local edits = require("abnormal.edits")
local markdown = require("abnormal.markdown")
local syntax = require("abnormal.syntax")
local row = require("abnormal.rows").row

local M = {}

local diff_limit = 40
local command_limit = 12
local output_limit = 6

local labels = { read = "read", edit = "edit", search = "search", execute = "run", fetch = "fetch", think = "think", delete = "delete", move = "move" }
local signs = { ["+"] = "AbAdd", ["-"] = "AbDelete" }
local answers = {
  allow_once = { key = 1, text = "Allow once" },
  allow_always = { key = 2, text = "Always allow" },
  reject_once = { key = 3, text = "Reject" },
  reject_always = { key = 4, text = "Always reject" },
}

-- Keys keep their meaning between requests: 1 always allows once and 3 always rejects.
-- An agent that offers two options of the same kind gets plain numbering and its own labels.
function M.choices(options)
  local by_key = {}
  for _, option in ipairs(options) do
    local answer = answers[option.kind]
    if not answer or by_key[answer.key] then
      local numbered = {}
      for index, item in ipairs(options) do
        numbered[index] = { key = index, text = item.name, option = item }
      end
      return numbered
    end
    by_key[answer.key] = { key = answer.key, text = answer.text, option = option }
  end
  local choices = {}
  for key = 1, 4 do
    choices[#choices + 1] = by_key[key]
  end
  return choices
end

function M.shorten(text, width)
  if vim.fn.strdisplaywidth(text) <= width then
    return text
  end
  return vim.fn.strcharpart(text, 0, math.max(1, width - 1)) .. "…"
end

local function relative(path, cwd)
  return vim.startswith(path, cwd .. "/") and path:sub(#cwd + 2) or path
end

local function shift(marks, columns)
  return vim.tbl_map(function(mark)
    return { mark[1] + columns, mark[2] + columns, mark[3] }
  end, marks or {})
end

local function diff_row(indent, sign, text, marks)
  return { segments = { { indent }, { sign, "AbDim" }, { text } }, marks = shift(marks, #indent + 1), line = signs[sign] }
end

-- Rows for lines of git diff output, where a line of "@" separates two hunks.
function M.patch_rows(path, lines, indent)
  local result = {}
  local code = vim.tbl_map(function(line)
    return line:sub(2)
  end, lines)
  local marks = syntax.marks(code, syntax.language_of(path))
  for index, line in ipairs(lines) do
    result[index] = line == "@" and row(indent .. "⋯", "AbDim") or diff_row(indent, line:sub(1, 1), code[index], marks[index])
  end
  return result
end

-- One call can change several files, and the person who approves it must see all of them.
local function edited_paths(block, context)
  local paths = {}
  for _, edit in ipairs(block.edits or {}) do
    local path = relative(edit.path, context.cwd)
    if not vim.list_contains(paths, path) then
      paths[#paths + 1] = path
    end
  end
  if #paths == 0 and block.path then
    paths[1] = relative(block.path, context.cwd)
  end
  return paths
end

local function line_numbers(lines, side)
  local numbers = {}
  for _, line in ipairs(lines) do
    numbers[#numbers + 1] = line[side]
  end
  return numbers
end

-- Forgets what was drawn before the colours of a language were available. Returns true when that applies.
function M.needs_colour(block)
  if block.diff and block.diff.needs_colour then
    block.diff = nil
    return true
  elseif block.markdown and block.markdown.needs_colour then
    block.markdown = nil
    return true
  end
  return false
end

-- The diff is worked out once per set of edits, because agents repeat tool updates many times.
local function diff_of(block, context)
  if block.diff and block.diff.edits == block.edits then
    return block.diff
  end
  local diff = { edits = block.edits, rows = {}, added = 0, removed = 0 }
  local paths = edited_paths(block, context)
  for index, edit in ipairs(block.edits) do
    local path = relative(edit.path, context.cwd)
    local same_file = index > 1 and path == relative(block.edits[index - 1].path, context.cwd)
    local lines, added, removed = edits.diff(edit)
    local language = syntax.language_of(edit.path)
    local old_marks, old_later = syntax.marks(edit.old, language, line_numbers(lines, "old"))
    local new_marks, new_later = syntax.marks(edit.new, language, line_numbers(lines, "new"))
    diff.needs_colour = diff.needs_colour or old_later or new_later
    diff.added, diff.removed = diff.added + added, diff.removed + removed
    if same_file then
      diff.rows[#diff.rows + 1] = row("    ⋯", "AbDim")
    elseif #paths > 1 then
      diff.rows[#diff.rows + 1] = row("    " .. path, "AbStrong")
    end
    for _, line in ipairs(lines) do
      if line.sign == "@" then
        diff.rows[#diff.rows + 1] = row("    ⋯", "AbDim")
      else
        local text = line.new and edit.new[line.new] or edit.old[line.old]
        local marks = line.new and new_marks[line.new] or old_marks[line.old]
        diff.rows[#diff.rows + 1] = diff_row("    ", line.sign, text, marks)
      end
    end
  end
  block.diff = diff
  return diff
end

local function add_limited(rows, items, limit, expanded)
  local shown = (expanded or #items <= limit) and #items or limit
  vim.list_extend(rows, items, 1, shown)
  if shown < #items then
    rows[#rows + 1] = row(("    … %d more lines, <CR> shows them"):format(#items - shown), "AbDim")
  end
end

local function dim_rows(lines)
  return vim.tbl_map(function(line)
    return row("    " .. line, "AbDim")
  end, lines)
end

-- How many lines were added and removed, for the right edge of a row.
function M.counts(added, removed)
  local parts = {}
  if added > 0 or removed == 0 then
    parts[1] = { "+" .. added, "AbGreen" }
  end
  if removed > 0 then
    parts[#parts + 1] = { (#parts > 0 and " -" or "-") .. removed, "AbRed" }
  end
  parts[#parts + 1] = { "  " }
  return parts
end

local function tool_result(block, context)
  if block.ask then
    return { { "needs you  ", "AbYellow" } }
  elseif block.rejected then
    return { { "rejected  ", "AbYellow" } }
  elseif block.status == "failed" then
    return { { "failed  ", "AbRed" } }
  elseif block.status == "stopped" then
    return { { "stopped  ", "AbDim" } }
  elseif block.edits then
    local diff = diff_of(block, context)
    return M.counts(diff.added, diff.removed)
  elseif block.status == "completed" then
    local lines = block.output and #block.output or 0
    return { { (block.tool == "read" and lines > 0) and lines .. " lines  " or "done  ", "AbDim" } }
  end
  return { { "running  ", "AbBlue" } }
end

local function add_card(rows, block, context)
  local verbs = { execute = "run", edit = "edit", delete = "delete", move = "move", fetch = "open" }
  local card = {}
  if block.tool == "execute" then
    for index, line in ipairs(vim.split(block.title or "", "\n", { plain = true })) do
      card[#card + 1] = row((index == 1 and "  $ " or "    ") .. line, "AbStrong", "AbCard")
    end
  else
    local paths = edited_paths(block, context)
    for index, target in ipairs(#paths > 0 and paths or { block.title or "" }) do
      card[index] = row("  " .. target, "AbStrong", "AbCard")
    end
  end

  rows[#rows + 1] = row("", nil, "AbCard")
  rows[#rows + 1] = row(("  %s wants to %s"):format(context.agent, verbs[block.tool] or "use a tool"), "AbYellow", "AbCard")
  vim.list_extend(rows, card, 1, block.expanded and #card or math.min(#card, command_limit))
  if not block.expanded and #card > command_limit then
    rows[#rows + 1] = row(("    … %d more lines, <CR> shows them"):format(#card - command_limit), "AbDim", "AbCard")
  end
  rows[#rows + 1] = row("", nil, "AbCard")
  local buttons = { { "  " } }
  for _, choice in ipairs(M.choices(block.ask)) do
    buttons[#buttons + 1] = { " " .. choice.key .. " ", "AbKey" }
    buttons[#buttons + 1] = { " " .. choice.text .. "   " }
  end
  rows[#rows + 1] = { segments = buttons, line = "AbCard" }
  rows[#rows + 1] = row("", nil, "AbCard")
end

local function add_tool(rows, block, context)
  if block.ask and block.tool == "execute" then
    -- The card shows the whole command, so a row above it would only repeat that.
    add_card(rows, block, context)
    return
  end
  local label = labels[block.tool] or "tool"
  local is_file = block.path and block.tool ~= "execute" and block.tool ~= "search"
  local target = is_file and table.concat(edited_paths(block, context), ", ") or block.title or ""
  local first_line = target:match("^[^\n]*")
  if #first_line < #target then
    first_line = first_line .. " …"
  end
  local right = tool_result(block, context)
  local right_text = vim.iter(right):map(function(part)
    return part[1]
  end):join("")
  local width = context.width - 10 - vim.fn.strdisplaywidth(right_text) - 1
  rows[#rows + 1] = { segments = { { ("  %-8s"):format(label), "AbBlue" }, { M.shorten(first_line, width) } }, right = right }

  if block.edits then
    add_limited(rows, diff_of(block, context).rows, diff_limit, block.expanded)
  elseif block.tool == "edit" and block.input and block.status ~= "completed" then
    -- An edit in a form this plugin does not know is shown as the agent sent it.
    add_limited(rows, dim_rows(block.input), diff_limit, block.expanded)
  end
  if block.output and (block.expanded or block.status == "failed" and not block.rejected) then
    add_limited(rows, dim_rows(block.output), output_limit, block.expanded)
  end
  if block.ask then
    add_card(rows, block, context)
  end
end

-- context: agent, cwd, width, previous (block above), final (no more text will arrive).
function M.render(block, context)
  local rows = {}
  local previous = context.previous
  local continues_steps = previous and previous.kind == "tool" and block.kind == "tool"
  if not continues_steps or previous.has_details then
    rows[1] = row("")
  end
  if block.kind == "user" then
    rows[#rows + 1] = row("", nil, "AbUser")
    for index, line in ipairs(block.lines) do
      rows[#rows + 1] = { segments = { { index == 1 and "  ❯ " or "    ", "AbBlue" }, { line, "AbStrong" } }, line = "AbUser" }
    end
    rows[#rows + 1] = row("", nil, "AbUser")
  elseif block.kind == "text" then
    block.markdown = block.markdown or markdown.new()
    block.spacer = block.spacer or rows[1]
    rows[1] = block.spacer
    vim.list_extend(rows, markdown.render(block.markdown, block.lines, context.final))
  elseif block.kind == "thought" then
    local first = vim.trim((block.lines[1]:gsub("%*%*", "")))
    rows[#rows + 1] = { segments = { { "  thought ", "AbDim" }, { M.shorten(first, context.width - 14), "AbDim" } } }
    if block.expanded then
      vim.list_extend(rows, dim_rows(vim.list_slice(block.lines, 2)))
    end
  elseif block.kind == "error" then
    for _, line in ipairs(block.lines) do
      rows[#rows + 1] = row("  " .. line, "AbRed")
    end
  else
    local rows_before = #rows
    add_tool(rows, block, context)
    block.has_details = #rows > rows_before + 1
  end
  return rows
end

return M
