-- Every session and what happened in it, as plain data. Nothing here touches a window or a buffer.
--
-- Session states: starting, idle, working, waiting, done, error, and saved for one of an earlier run of Neovim
-- that has not been opened yet.
-- Block kinds:
--   { kind = "user" | "text" | "thought" | "error", lines = { ... } }
--   { kind = "tool", id, tool, status, title, path, input, output, edits, ask, rejected }
local M = { sessions = {} }

local listeners = {}
local next_id = 0

-- listener(session, index): index is the changed block, or nil when only the session changed.
function M.subscribe(listener)
  listeners[#listeners + 1] = listener
end

local function changed(session, index)
  -- The agent may still send something after its session was closed.
  if session.closed then
    return
  end
  for _, listener in ipairs(listeners) do
    listener(session, index)
  end
end

local function touch(session, index)
  -- Loading an old conversation does not make it new.
  if not session.restoring then
    session.updated_at = os.time()
  end
  changed(session, index)
end

function M.add_session(fields)
  next_id = next_id + 1
  local session = vim.tbl_extend("force", {
    id = next_id,
    title = "New session",
    state = "starting",
    updated_at = os.time(),
    blocks = {},
  }, fields)
  M.sessions[#M.sessions + 1] = session
  changed(session)
  return session
end

function M.remove_session(session)
  session.closed = true
  M.sessions = vim.tbl_filter(function(other)
    return other ~= session
  end, M.sessions)
end

-- Leaves the time alone, because agents also send titles and token counts when nothing happens.
function M.set(session, fields)
  for name, value in pairs(fields) do
    session[name] = value
  end
  changed(session)
end

local function add_block(session, block)
  session.blocks[#session.blocks + 1] = block
  touch(session, #session.blocks)
  return block
end

-- Streamed text arrives in pieces, so it joins the last block when that block has the same kind.
function M.append(session, kind, text)
  local block = session.blocks[#session.blocks]
  if not block or block.kind ~= kind then
    text = text:gsub("^%s*\n", "")
    if text == "" then
      return
    end
    add_block(session, { kind = kind, lines = vim.split(text, "\n", { plain = true }) })
    return
  end
  local pieces = vim.split(text, "\n", { plain = true })
  block.lines[#block.lines] = block.lines[#block.lines] .. pieces[1]
  vim.list_extend(block.lines, pieces, 2)
  touch(session, #session.blocks)
end

function M.add_text(session, kind, text)
  return add_block(session, { kind = kind, lines = vim.split(text, "\n", { plain = true }) })
end

function M.find_tool(session, id)
  for index = #session.blocks, 1, -1 do
    if session.blocks[index].id == id then
      return session.blocks[index], index
    end
  end
end

-- Later updates carry only what changed, so missing fields keep their value.
function M.tool(session, id, fields)
  local block, index = M.find_tool(session, id)
  if not block then
    return add_block(session, vim.tbl_extend("force", { kind = "tool", id = id, status = "pending" }, fields))
  end
  for name, value in pairs(fields) do
    block[name] = value
  end
  touch(session, index)
  return block
end

-- Blocks waiting for an answer, oldest first.
function M.pending(session)
  return vim.tbl_filter(function(block)
    return block.ask ~= nil
  end, session.blocks)
end

function M.ask(session, id, options)
  M.tool(session, id, { ask = options })
  M.set(session, { state = "waiting" })
end

function M.answered(session, block, rejected)
  block.ask = nil
  block.rejected = rejected
  local _, index = M.find_tool(session, block.id)
  if session.state == "waiting" and #M.pending(session) == 0 then
    session.state = "working"
  end
  touch(session, index)
end

function M.begin_turn(session)
  M.set(session, { state = "working", started_at = os.time() })
end

local function stop_tools(session)
  for index, block in ipairs(session.blocks) do
    if block.kind == "tool" and (block.ask or block.status == "pending" or block.status == "in_progress") then
      block.ask = nil
      block.status = "stopped"
      changed(session, index)
    end
  end
end

-- The history of a conversation that was interrupted may end in the middle of a step.
function M.finish_restoring(session)
  stop_tools(session)
  session.restoring = false
end

function M.finish_turn(session, error_message)
  stop_tools(session)
  if error_message then
    M.add_text(session, "error", error_message)
  end
  session.state = error_message and "error" or "done"
  touch(session)
  session.restoring = false
end

-- Sessions with an agent, without those of an earlier run that nobody opened.
function M.opened()
  return vim.tbl_filter(function(session)
    return session.state ~= "saved"
  end, M.sessions)
end

function M.count(state)
  local count = 0
  for _, session in ipairs(M.sessions) do
    count = count + (session.state == state and 1 or 0)
  end
  return count
end

return M
