local blocks = require("abnormal.blocks")
local rows = require("abnormal.rows")
local store = require("abnormal.store")

local M = {}

local looks = {
  waiting = { icon = "●", highlight = "AbYellow" },
  working = { icon = "▸", highlight = "AbBlue" },
  starting = { icon = "▸", highlight = "AbBlue" },
  done = { icon = "✓", highlight = "AbGreen" },
  idle = { icon = "○", highlight = "AbDim" },
  error = { icon = "✗", highlight = "AbRed" },
}
local groups = {
  { title = "NEEDS YOU", highlight = "AbYellow", states = { "waiting" } },
  { title = "WORKING", highlight = "AbBlue", states = { "working", "starting" } },
  { title = "FAILED", highlight = "AbRed", states = { "error" } },
  { title = "DONE", highlight = "AbGreen", states = { "done" } },
  { title = "READY", highlight = "AbDim", states = { "idle" } },
}

function M.icon(session)
  return looks[session.state].icon
end

function M.place(session)
  return session.project .. (session.branch and "/" .. session.branch or "")
end

local function age(session)
  local seconds = os.time() - session.updated_at
  if seconds < 10 then
    return "now"
  elseif seconds < 60 then
    return seconds .. "s"
  elseif seconds < 3600 then
    return math.floor(seconds / 60) .. "m"
  end
  return math.floor(seconds / 3600) .. "h"
end

-- Returns a map from line number to session, for the keys in the sidebar.
function M.draw(buf, current, width)
  local shown, by_line = { rows.row("") }, {}
  for _, group in ipairs(groups) do
    local members = vim.tbl_filter(function(session)
      return vim.list_contains(group.states, session.state)
    end, store.sessions)
    if #members > 0 then
      shown[#shown + 1] = rows.row("  " .. group.title, group.highlight)
      for _, session in ipairs(members) do
        local selected = session == current and "AbSelected" or nil
        local time = " " .. age(session) .. "  "
        local title = blocks.shorten(session.title, width - 4 - #time)
        local place = blocks.shorten(session.agent .. "  " .. M.place(session), width - 6)
        shown[#shown + 1] = {
          segments = { { "  " .. M.icon(session) .. " ", looks[session.state].highlight }, { title, "AbStrong" } },
          line = selected,
          right = { time, "AbDim" },
        }
        by_line[#shown] = session
        shown[#shown + 1] = rows.row("    " .. place, "AbDim", selected)
        by_line[#shown] = session
      end
      shown[#shown + 1] = rows.row("")
    end
  end
  rows.set(buf, shown)
  return by_line
end

return M
