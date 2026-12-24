-- Writes styled rows into a buffer.
--
-- A row is { segments = { { text, highlight }, ... } } with three optional fields:
--   line   highlight for the whole line
--   right  { { text, highlight }, ... } shown at the right edge
--   marks  { { from, to, highlight }, ... } byte ranges, for syntax colours
local M = {}

local api = vim.api
local namespace = api.nvim_create_namespace("abnormal")

function M.row(text, highlight, line, right)
  return { segments = { { text, highlight } }, line = line, right = right }
end

local function text_of(row)
  local parts = {}
  for index, segment in ipairs(row.segments) do
    parts[index] = segment[1]
  end
  return (table.concat(parts):gsub("[\r\n]", " "))
end

local function decorate(buf, line, row)
  local column = 0
  for _, segment in ipairs(row.segments) do
    local stop = column + #segment[1]
    if segment[2] and stop > column then
      api.nvim_buf_set_extmark(buf, namespace, line, column, { end_col = stop, hl_group = segment[2] })
    end
    column = stop
  end
  for _, mark in ipairs(row.marks or {}) do
    api.nvim_buf_set_extmark(buf, namespace, line, mark[1], { end_col = mark[2], hl_group = mark[3] })
  end
  if row.line then
    api.nvim_buf_set_extmark(buf, namespace, line, 0, { end_row = line + 1, hl_group = row.line, hl_eol = true, priority = 10, strict = false })
  end
  if row.right then
    api.nvim_buf_set_extmark(buf, namespace, line, 0, { virt_text = row.right, virt_text_pos = "right_align", hl_mode = "combine" })
  end
end

-- Clears before writing, because marks of deleted lines would slide onto the next block.
-- nvim_buf_clear_namespace also removes marks that end here, and those belong to the line above.
local function clear(buf, first, count)
  if count > 0 then
    for _, mark in ipairs(api.nvim_buf_get_extmarks(buf, namespace, { first, 0 }, { first + count - 1, -1 }, {})) do
      api.nvim_buf_del_extmark(buf, namespace, mark[1])
    end
  end
end

-- Replaces old rows, which start at line first (0-based), with new ones.
-- Only lines whose text differs are rewritten, so cursors and views elsewhere stay put.
function M.replace(buf, first, old, new)
  local same = 0
  while same < #old and same < #new and old[same + 1] == new[same + 1] do
    same = same + 1
  end
  if same == #old and same == #new then
    return
  end
  first = first + same
  local old_count, new_count = #old - same, #new - same
  local lines = {}
  for index = 1, new_count do
    lines[index] = text_of(new[same + index])
  end

  clear(buf, first, old_count)
  local current = api.nvim_buf_get_lines(buf, first, first + old_count, false)
  local head = 0
  while head < old_count and head < new_count and current[head + 1] == lines[head + 1] do
    head = head + 1
  end
  local tail = 0
  while tail < old_count - head and tail < new_count - head and current[old_count - tail] == lines[new_count - tail] do
    tail = tail + 1
  end
  if head + tail < math.max(old_count, new_count) then
    vim.bo[buf].modifiable = true
    api.nvim_buf_set_lines(buf, first + head, first + old_count - tail, false, vim.list_slice(lines, head + 1, new_count - tail))
    vim.bo[buf].modifiable = false
  end
  for index = 1, new_count do
    decorate(buf, first + index - 1, new[same + index])
  end
end

local shown = {}

-- For buffers whose whole content is one list of rows.
function M.set(buf, new)
  M.replace(buf, 0, shown[buf] or { M.row("") }, new)
  shown[buf] = new
end

-- What stands before the text of a list item, a changed line, a prompt or a command. Wrapped lines start below the text.
local lead = [[^\s*\%([-+❯$]\s*\|\d\+[.)]\s\+\)]]

function M.new_buffer(filetype)
  local buf = api.nvim_create_buf(false, true)
  vim.bo[buf].bufhidden = "hide"
  vim.bo[buf].modifiable = false
  vim.bo[buf].filetype = filetype
  vim.bo[buf].formatlistpat = lead
  return buf
end

return M
