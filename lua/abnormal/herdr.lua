-- Shows the state of all sessions together in the sidebar of herdr.
local store = require("abnormal.store")

local M = {}

local identity = { "--source", "abnormal.nvim", "--agent", "abnormal" }
local reported
local running, queued = false, nil

-- A pane has one state, so a session that waits for the user comes before one that works.
local function combined_state()
  if store.count("waiting") > 0 then
    return "blocked"
  elseif store.count("working") > 0 then
    return "working"
  end
  return "idle"
end

local function command(name, ...)
  -- herdr ignores a report with a lower number than the last one, also after a restart of Neovim.
  local seconds, microseconds = vim.uv.gettimeofday()
  local result = { "herdr", "pane", name }
  vim.list_extend(result, identity)
  vim.list_extend(result, { "--seq", ("%d"):format(seconds * 1e6 + microseconds) })
  return vim.list_extend(result, { ... })
end

local function send(state)
  running = true
  local ok = pcall(vim.system, command("report-agent", "--state", state, vim.env.HERDR_PANE_ID), {}, vim.schedule_wrap(function()
    running = false
    if queued then
      local next_state = queued
      queued = nil
      send(next_state)
    end
  end))
  running = ok
end

function M.update()
  if not vim.env.HERDR_PANE_ID or vim.env.HERDR_PANE_ID == "" or #store.opened() == 0 and not reported then
    return
  end
  local state = combined_state()
  if state == reported then
    return
  end
  reported = state
  if running then
    queued = state
  else
    send(state)
  end
end

-- herdr goes back to its own detection when Neovim exits.
function M.release()
  if reported then
    pcall(function()
      vim.system(command("release-agent", vim.env.HERDR_PANE_ID)):wait(1000)
    end)
  end
end

return M
