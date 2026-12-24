-- The part of Markdown that agents use in chat. Finished lines are rendered once and reused,
-- so a long answer costs the same per update as a short one.
local syntax = require("abnormal.syntax")

local M = {}

local indent = "  "

function M.new()
  return { done = 0, rows = {} }
end

-- The marks themselves are left out. Concealed text would still count when Neovim wraps a line.
local function inline(text, segments)
  local position = 1
  while position <= #text do
    local code_from, code_to = text:find("`[^`]+`", position)
    local bold_from, bold_to = text:find("%*%*[^*]+%*%*", position)
    local is_code = code_from and (not bold_from or code_from < bold_from)
    local from, to = code_from, code_to
    if not is_code then
      from, to = bold_from, bold_to
    end
    if not from then
      break
    end
    local width = is_code and 1 or 2
    local highlight = is_code and "AbInlineCode" or "AbStrong"
    segments[#segments + 1] = { text:sub(position, from - 1) }
    segments[#segments + 1] = { text:sub(from + width, to - width), highlight }
    position = to + 1
  end
  segments[#segments + 1] = { text:sub(position) }
  return { segments = segments }
end

local function prose(text)
  if vim.trim(text) == "" then
    return { segments = { { "" } } }
  end
  local heading = text:match("^#+%s+(.*)$")
  if heading then
    return { segments = { { indent }, { heading, "AbHeading" } } }
  end
  local lead, item = text:match("^(%s*)[-*]%s+(.*)$")
  if lead then
    return inline(item, { { indent .. lead }, { "- ", "AbBlue" } })
  end
  local before, number, step = text:match("^(%s*)(%d+[.)]%s+)(.*)$")
  if number then
    return inline(step, { { indent .. before }, { number, "AbBlue" } })
  end
  return inline(text, { { indent } })
end

local function code_row(text, marks)
  local row = { segments = { { indent .. indent .. text } }, line = "AbCode" }
  if marks then
    row.marks = vim.tbl_map(function(mark)
      return { mark[1] + 4, mark[2] + 4, mark[3] }
    end, marks)
  end
  return row
end

local function close_code(cache)
  local code = cache.code
  local marks, later = syntax.marks(code.lines, syntax.language_of_label(code.language))
  cache.needs_colour = cache.needs_colour or later
  for index, line in ipairs(code.lines) do
    cache.rows[code.first + index - 1] = code_row(line, marks[index])
  end
  cache.code = nil
end

local function add_line(cache, text)
  local fence = text:match("^%s*```+%s*([%w_+-]*)")
  if fence then
    if cache.code then
      close_code(cache)
      cache.rows[#cache.rows + 1] = { segments = { { "" } }, line = "AbCode" }
    else
      cache.rows[#cache.rows + 1] = { segments = { { "" } }, line = "AbCode", right = { { fence .. "  ", "AbDim" } } }
      cache.code = { language = fence, lines = {}, first = #cache.rows + 1 }
    end
  elseif cache.code then
    table.insert(cache.code.lines, text)
    cache.rows[#cache.rows + 1] = code_row(text)
  else
    cache.rows[#cache.rows + 1] = prose(text)
  end
end

local function is_blank(row)
  return row.segments[1][1] == "" and not row.line
end

-- final: no more text will arrive for these lines.
function M.render(cache, lines, final)
  local complete = final and #lines or #lines - 1
  while cache.done < complete do
    cache.done = cache.done + 1
    add_line(cache, lines[cache.done])
  end
  local rows = vim.list_slice(cache.rows)
  if not final then
    local last = lines[#lines]
    rows[#rows + 1] = cache.code and code_row(last) or prose(last)
  end
  while #rows > 1 and is_blank(rows[#rows]) do
    rows[#rows] = nil
  end
  return rows
end

return M
