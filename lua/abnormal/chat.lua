-- One chat buffer per session. Only blocks that changed are drawn again.
local blocks = require("abnormal.blocks")
local rows = require("abnormal.rows")
local store = require("abnormal.store")

local api = vim.api
local frames = { "⠋", "⠙", "⠹", "⠸", "⠼", "⠴", "⠦", "⠧", "⠇", "⠏" }
local Chat = {}
Chat.__index = Chat

local M = {}

function M.new(session)
  local self = setmetatable({ session = session, rows = {}, dirty = {}, tail = { rows.row("") }, width = 80, at_end = true }, Chat)
  self.buf = rows.new_buffer("abnormal-chat")
  return self
end

function Chat:mark(index)
  self.dirty[index] = true
  if index > 1 and not self.rows[index] then
    -- A new block means the one above has received its last line.
    self.dirty[index - 1] = true
  elseif self.rows[index + 1] then
    -- The next block keeps its distance from a step that shows details.
    self.dirty[index + 1] = true
  end
end

function Chat:mark_all()
  for index in ipairs(self.session.blocks) do
    self.dirty[index] = true
  end
end

function Chat:mark_uncoloured()
  for index, block in ipairs(self.session.blocks) do
    if blocks.needs_colour(block) then
      self.dirty[index] = true
    end
  end
end

function Chat:windows()
  return vim.tbl_filter(function(win)
    return api.nvim_win_get_buf(win) == self.buf
  end, api.nvim_list_wins())
end

local function is_at_end(win, buf)
  return api.nvim_win_get_cursor(win)[1] >= api.nvim_buf_line_count(buf)
end

local function go_to_end(win, buf)
  api.nvim_win_set_cursor(win, { api.nvim_buf_line_count(buf), 0 })
  api.nvim_win_call(win, function()
    vim.cmd("normal! zb")
  end)
end

local function elapsed(seconds)
  return seconds < 60 and seconds .. "s" or ("%dm %02ds"):format(math.floor(seconds / 60), seconds % 60)
end

-- The only moving part of the workspace.
function Chat:tail_rows()
  local session = self.session
  local spinner = frames[math.floor(vim.uv.now() / 120) % #frames + 1]
  if session.state == "working" then
    local last = session.blocks[#session.blocks]
    local text = ({ text = "Writing", thought = "Thinking" })[last and last.kind] or "Working"
    local time = elapsed(os.time() - (session.started_at or os.time()))
    return { rows.row(""), { segments = { { "  " .. spinner .. " ", "AbBlue" }, { text .. "  " .. time, "AbDim" } } } }
  elseif session.state == "starting" then
    return { rows.row(""), { segments = { { "  " .. spinner .. " ", "AbBlue" }, { "Starting " .. session.agent, "AbDim" } } } }
  elseif #session.blocks == 0 then
    return {
      rows.row(""),
      rows.row("  " .. session.project .. (session.branch and "/" .. session.branch or ""), "AbStrong"),
      rows.row("  Write what you want and press Enter to send it to " .. session.agent .. ". Ctrl-j starts a new line.", "AbDim"),
      rows.row("  /model chooses the model, /agent starts Claude Code, Codex or another agent.", "AbDim"),
    }
  end
  return { rows.row("") }
end

function Chat:flush()
  local session = self.session
  local lines_before = api.nvim_buf_line_count(self.buf)
  local following = vim.tbl_filter(function(win)
    return is_at_end(win, self.buf)
  end, self:windows())
  local line = 0
  for index, block in ipairs(session.blocks) do
    if self.dirty[index] then
      local new = blocks.render(block, {
        agent = session.agent,
        cwd = session.cwd,
        width = self.width,
        previous = session.blocks[index - 1],
        final = index < #session.blocks or session.state ~= "working",
      })
      rows.replace(self.buf, line, self.rows[index] or {}, new)
      self.rows[index] = new
    end
    line = line + #self.rows[index]
  end
  -- A conversation that failed to load starts over with fewer blocks.
  while #self.rows > #session.blocks do
    rows.replace(self.buf, line, table.remove(self.rows, #session.blocks + 1), {})
  end
  self.dirty = {}
  self:draw_tail()
  if api.nvim_buf_line_count(self.buf) ~= lines_before then
    for _, win in ipairs(following) do
      go_to_end(win, self.buf)
    end
  end
end

function Chat:draw_tail()
  local tail = self:tail_rows()
  rows.replace(self.buf, api.nvim_buf_line_count(self.buf) - #self.tail, self.tail, tail)
  self.tail = tail
end

-- Call before the window shows something else, and after it shows this chat.
function Chat:leave(win)
  self.at_end = is_at_end(win, self.buf)
end

function Chat:enter(win)
  if self.at_end then
    go_to_end(win, self.buf)
  end
end

function Chat:resize(width)
  if width ~= self.width then
    self.width = width
    self:mark_all()
  end
end

-- The block on a buffer line, or nil.
function Chat:block_at(line)
  local last = 0
  for index, shown in ipairs(self.rows) do
    last = last + #shown
    if line <= last then
      return self.session.blocks[index], index
    end
  end
end

-- The request that a number key answers: the one under the cursor, or the oldest.
function Chat:ask_at(line)
  local block = self:block_at(line)
  if block and block.ask then
    return block
  end
  return store.pending(self.session)[1]
end

return M
