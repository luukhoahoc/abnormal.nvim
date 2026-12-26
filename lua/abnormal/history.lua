-- Remembers the sessions of earlier runs of Neovim, so they can be opened again.
-- Only what is needed to find a conversation is stored. The agent keeps the conversation itself.
local permissions = require("abnormal.permissions")
local state = require("abnormal.state")
local store = require("abnormal.store")

local M = {}

local max_sessions = 50
local fields = { "acp_id", "agent", "permission", "own_mode", "chosen_model", "cwd", "worktree", "root", "project", "branch", "title", "named" }

-- What was last written for each session, to write only when something changed.
local written = {}
local restored = false

local function describe(session)
  local entry = {}
  for _, name in ipairs(fields) do
    entry[name] = session[name]
  end
  return entry
end

local function is_same(entry, session)
  return entry.acp_id == session.acp_id and entry.agent == session.agent
end

-- entry.server and entry.pid are the Neovim that opened the session last. After a restart of the computer
-- another program may have the same pid, and a process that Neovim started may hold on to its server.
local function is_open_elsewhere(entry)
  if not entry.pid or entry.server == "" or entry.server == vim.v.servername or vim.uv.kill(entry.pid, 0) ~= 0 then
    return false
  end
  local mode = entry.server:find(":%d+$") and "tcp" or "pipe"
  local ok, channel = pcall(vim.fn.sockconnect, mode, entry.server)
  if ok and channel > 0 then
    vim.fn.chanclose(channel)
    return true
  end
  return false
end

local function without(entries, session)
  return vim.tbl_filter(function(entry)
    return not is_same(entry, session)
  end, entries or {})
end

function M.save(session)
  local entry = describe(session)
  entry.updated_at = session.updated_at
  entry.server, entry.pid = vim.v.servername, vim.uv.os_getpid()
  state.update(function(data)
    data.sessions = without(data.sessions, session)
    table.insert(data.sessions, entry)
    table.sort(data.sessions, function(a, b)
      return a.updated_at > b.updated_at
    end)
    data.sessions = vim.list_slice(data.sessions, 1, max_sessions)
  end)
end

function M.forget(session)
  written[session] = nil
  if session.acp_id then
    state.update(function(data)
      data.sessions = without(data.sessions, session)
    end)
  end
end

-- An empty session has nothing to come back to, and one without a manager is not running here.
local function save_when_changed(session)
  if not session.manager or not session.acp_id or session.restoring or #session.blocks == 0 then
    return
  end
  local now = describe(session)
  now.state = session.state
  if not vim.deep_equal(now, written[session]) then
    written[session] = now
    M.save(session)
  end
end

store.subscribe(function(session, index)
  if not index then
    save_when_changed(session)
  end
end)

-- Another Neovim may have opened the session after this one read the list.
function M.is_open_elsewhere(session)
  for _, entry in ipairs(state.read().sessions or {}) do
    if is_same(entry, session) then
      return is_open_elsewhere(entry)
    end
  end
  return false
end

-- Lists the sessions of earlier runs, the newest first. No agent starts.
function M.restore()
  if restored then
    return
  end
  restored = true
  for _, entry in ipairs(state.read().sessions or {}) do
    local is_known = vim.iter(store.sessions):any(function(session)
      return is_same(entry, session)
    end)
    if not is_known and permissions.rule(entry.agent, entry.permission) and not is_open_elsewhere(entry) then
      entry.server, entry.pid = nil, nil
      store.add_session(vim.tbl_extend("force", entry, { state = "saved", queue = {} }))
    end
  end
end

-- The newest session of this folder, also one of an earlier run.
function M.last_in(cwd)
  local last
  for _, session in ipairs(store.sessions) do
    if session.cwd == cwd and (not last or session.updated_at > last.updated_at) then
      last = session
    end
  end
  return last
end

return M
