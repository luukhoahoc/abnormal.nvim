-- The list of sessions, grouped by what they need or by project and worktree.
local blocks = require("abnormal.blocks")
local rows = require("abnormal.rows")
local store = require("abnormal.store")
local worktree = require("abnormal.worktree")

local M = { by_project = false }

local looks = {
  waiting = { icon = "●", highlight = "AbYellow" },
  working = { icon = "◆", highlight = "AbBlue" },
  starting = { icon = "◆", highlight = "AbBlue" },
  done = { icon = "✓", highlight = "AbGreen" },
  idle = { icon = "○", highlight = "AbDim" },
  error = { icon = "✗", highlight = "AbRed" },
  saved = { icon = "◌", highlight = "AbDim" },
}
local groups = {
  { title = "NEEDS YOU", highlight = "AbYellow", states = { "waiting" } },
  { title = "WORKING", highlight = "AbBlue", states = { "working", "starting" } },
  { title = "FAILED", highlight = "AbRed", states = { "error" } },
  { title = "DONE", highlight = "AbGreen", states = { "done" } },
  { title = "READY", highlight = "AbDim", states = { "idle" } },
  { title = "EARLIER", highlight = "AbDim", states = { "saved" } },
}

function M.icon(session)
  return looks[session.state].icon
end

function M.highlight(session)
  return looks[session.state].highlight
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
  elseif seconds < 86400 then
    return math.floor(seconds / 3600) .. "h"
  end
  return math.floor(seconds / 86400) .. "d"
end

local function session_row(session, selected, indent, detail, width)
  local right = " " .. detail .. age(session) .. "  "
  return {
    segments = {
      { indent .. M.icon(session) .. " ", looks[session.state].highlight },
      { blocks.shorten(session.title, width - #indent - 2 - #right), session.state ~= "saved" and "AbStrong" or nil },
    },
    line = selected,
    right = { { right, "AbDim" } },
  }
end

local function members_of(group)
  return vim.tbl_filter(function(session)
    return vim.list_contains(group.states, session.state)
  end, store.sessions)
end

-- Every session, those that need the user first.
function M.ordered()
  return vim.iter(groups):map(members_of):flatten():totable()
end

local function add_states(add, current, width)
  for _, group in ipairs(groups) do
    local members = members_of(group)
    if #members > 0 then
      add(rows.row("  " .. group.title, group.highlight))
      for _, session in ipairs(members) do
        local item = { session = session, root = session.root, path = session.worktree }
        local selected = session == current and "AbSelected" or nil
        if session.state == "saved" then
          -- There can be many of these, so each gets one line.
          add(session_row(session, selected, "  ", session.agent .. " ", width), item)
        else
          add(session_row(session, selected, "  ", "", width), item)
          add(rows.row("    " .. blocks.shorten(session.agent .. "  " .. M.place(session), width - 6), "AbDim", selected), item)
        end
      end
      add(rows.row(""))
    end
  end
end

-- Projects in the order of their first session. Worktrees without a session are listed too.
local function projects()
  local list, by_key = {}, {}
  for _, session in ipairs(store.sessions) do
    local key = session.root or session.worktree
    local project = by_key[key]
    if not project then
      project = { name = session.project, root = session.root, worktrees = {}, by_path = {} }
      for _, known in ipairs(worktree.known[key] or {}) do
        local shown = { path = known.path, branch = known.branch, sessions = {} }
        project.worktrees[#project.worktrees + 1] = shown
        project.by_path[known.path] = shown
      end
      by_key[key] = project
      list[#list + 1] = project
    end
    local place = project.by_path[session.worktree]
    if not place then
      place = { path = session.worktree, branch = session.branch, sessions = {} }
      project.worktrees[#project.worktrees + 1] = place
      project.by_path[session.worktree] = place
    end
    place.sessions[#place.sessions + 1] = session
  end
  return list
end

local function add_projects(add, current, width)
  for _, project in ipairs(projects()) do
    add(rows.row("  " .. blocks.shorten(project.name, width - 4), "AbStrong"))
    for _, place in ipairs(project.worktrees) do
      local item = { root = project.root, path = place.path }
      local note = #place.sessions == 0 and "no session  " or ""
      local branch = blocks.shorten(place.branch or vim.fs.basename(place.path), width - 5 - #note)
      add(rows.row("    " .. branch, "AbHeading", nil, { { note, "AbDim" } }), item)
      for _, session in ipairs(place.sessions) do
        local selected = session == current and "AbSelected" or nil
        add(session_row(session, selected, "    ", session.agent .. " ", width), { session = session, root = project.root, path = place.path })
      end
    end
    add(rows.row(""))
  end
end

-- Returns a map from line number to { session, root, path }, for the keys in the sidebar.
-- session is nil on a worktree, and root is nil outside git.
function M.draw(buf, current, width)
  local shown, by_line = { rows.row("") }, {}
  local function add(row, item)
    shown[#shown + 1] = row
    by_line[#shown] = item
  end
  if #store.sessions == 0 then
    add(rows.row("  No sessions. Press n to start one.", "AbDim"))
  elseif M.by_project then
    add_projects(add, current, width)
  else
    add_states(add, current, width)
  end
  rows.set(buf, shown)
  return by_line
end

return M
