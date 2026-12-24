-- A layout is plain data: { "row" | "col", child, child, ... } where a child is { panel } or another tree.
--   size  cells, or a share of the parent when it is below 1. Children without a size share the rest
--   min   leave the panel out when the screen has fewer columns than this
local config = require("abnormal.config")
local state = require("abnormal.state")

local api = vim.api
local M = { current = "Cockpit" }

-- The slot of the layout that the user saves.
local saved_name = "Mine"
local saved_index = 7

local builtin = {
  {
    name = "Cockpit",
    tree = { "row", { "sessions", size = 34, min = 120 }, { "col", { "chat" }, { "prompt", size = 5 } }, { "changes", size = 0.33, min = 150 } },
  },
  {
    name = "Focus",
    tree = { "row", { "blank", size = 0.2, min = 120 }, { "col", { "chat" }, { "prompt", size = 5 } }, { "blank", size = 0.2, min = 120 } },
  },
  {
    name = "Pair",
    tree = { "row", { "code", min = 100 }, { "col", { "chat" }, { "prompt", size = 5 }, size = 0.45 } },
  },
  {
    name = "Watch",
    tree = { "col", { "row", { "chat" }, { "chat", min = 100 }, { "chat", min = 150 } }, { "prompt", size = 5 } },
  },
  {
    name = "Build",
    tree = {
      "row",
      { "sessions", size = 30, min = 150 },
      { "col", { "code" }, { "terminal", size = 0.3 } },
      { "col", { "changes" }, { "prompt", size = 5 }, size = 0.4, min = 110 },
    },
  },
  {
    name = "Web",
    tree = { "row", { "browser", min = 100 }, { "col", { "chat" }, { "prompt", size = 7 }, size = 0.4 } },
  },
}

local panels = { "sessions", "chat", "prompt", "changes", "code", "terminal", "browser", "blank" }
local repeatable = { "chat", "blank" }

local function is_branch(node)
  return node[1] == "row" or node[1] == "col"
end

-- Returns what is wrong with a tree that a user wrote, or nil.
local function problem(node, seen)
  if type(node) ~= "table" then
    return "expected a table, got " .. vim.inspect(node)
  end
  for _, field in ipairs({ "size", "min" }) do
    if node[field] ~= nil and (type(node[field]) ~= "number" or node[field] <= 0) then
      return field .. " must be a number above 0, got " .. vim.inspect(node[field])
    end
  end
  if is_branch(node) then
    if #node < 2 then
      return "a " .. node[1] .. " needs at least one panel"
    end
    for index = 2, #node do
      local found = problem(node[index], seen)
      if found then
        return found
      end
    end
    return nil
  end
  if not vim.list_contains(panels, node[1]) then
    return "unknown panel " .. vim.inspect(node[1]) .. ", use one of " .. table.concat(panels, ", ")
  elseif seen[node[1]] and not vim.list_contains(repeatable, node[1]) then
    return "the panel " .. node[1] .. " can appear only once"
  end
  seen[node[1]] = true
end

-- JSON has no tables that are both a list and a map, so saved trees use another shape.
local function to_json(node)
  local saved = { size = node.size, min = node.min }
  if is_branch(node) then
    saved.split = node[1]
    saved.children = vim.tbl_map(to_json, vim.list_slice(node, 2))
  else
    saved.panel = node[1]
  end
  return saved
end

local function from_json(saved)
  local node = { saved.split or saved.panel, size = saved.size, min = saved.min }
  for _, child in ipairs(saved.children or {}) do
    node[#node + 1] = from_json(child)
  end
  return node
end

local layouts, loaded_options

-- Every layout by number: 1 to 6 are built in, 7 is the saved one and may be missing, the rest come from the config.
function M.all()
  if layouts and loaded_options == config.options then
    return layouts
  end
  layouts, loaded_options = vim.deepcopy(builtin), config.options
  local next_index = saved_index + 1
  for _, item in ipairs(config.options.layouts) do
    local wrong = type(item.name) ~= "string" and "it needs a name" or problem(item.tree, {})
    if wrong then
      vim.notify(("abnormal.nvim: layout %s skipped: %s"):format(item.name or "without a name", wrong), vim.log.levels.WARN)
    else
      local index = M.find(item.name)
      if not index then
        index = next_index
        next_index = next_index + 1
      end
      layouts[index] = item
    end
  end
  local saved = state.read().layout
  if saved then
    local ok, tree = pcall(from_json, saved)
    if ok and not problem(tree, {}) then
      layouts[saved_index] = { name = saved_name, tree = tree }
    end
  end
  return layouts
end

function M.find(name)
  for index, item in pairs(M.all()) do
    if item.name == name then
      return index
    end
  end
end

function M.next_index()
  local indexes = vim.tbl_keys(M.all())
  table.sort(indexes)
  local current = M.find(M.current)
  for _, index in ipairs(indexes) do
    if current and index > current then
      return index
    end
  end
  return indexes[1]
end

function M.save(tree)
  M.all()[saved_index] = { name = saved_name, tree = tree }
  M.current = saved_name
  return state.update(function(data)
    data.layout = to_json(tree)
  end)
end

-- Building ------------------------------------------------------------------

local function is_shown(node)
  if vim.o.columns < (node.min or 0) then
    return false
  elseif not is_branch(node) then
    return true
  end
  for index = 2, #node do
    if is_shown(node[index]) then
      return true
    end
  end
  return false
end

-- True when the screen is too narrow for some panel of the tree.
function M.hides_panels(node)
  if not is_shown(node) then
    return true
  end
  for index = 2, #node do
    if M.hides_panels(node[index]) then
      return true
    end
  end
  return false
end

local function cells(size, total)
  return size < 1 and math.floor(total * size) or size
end

-- Splits win into the tree and calls place(win, panel, min) for every panel.
-- min includes the limits of the branches above, so M.capture() can give it back.
function M.build(node, win, place, min)
  min = math.max(min or 0, node.min or 0)
  if not is_branch(node) then
    place(win, node[1], min)
    return
  end
  local children = vim.tbl_filter(is_shown, vim.list_slice(node, 2))
  if #children == 0 then
    children = { node[2] }
  end
  local horizontal = node[1] == "row"
  local get = horizontal and api.nvim_win_get_width or api.nvim_win_get_height
  local set = horizontal and api.nvim_win_set_width or api.nvim_win_set_height
  local total = get(win)
  local fixed, flexible = 0, 0
  for _, child in ipairs(children) do
    fixed = fixed + (child.size and cells(child.size, total) or 0)
    flexible = flexible + (child.size and 0 or 1)
  end
  local share = math.max(1, math.floor((total - fixed - #children + 1) / math.max(flexible, 1)))
  local wins = { win }
  for index = 2, #children do
    wins[index] = api.nvim_open_win(api.nvim_win_get_buf(win), false, { split = horizontal and "right" or "below", win = wins[index - 1] })
  end
  for index = 1, #children - 1 do
    local size = children[index].size
    set(wins[index], size and cells(size, total) or share)
  end
  for index, child in ipairs(children) do
    M.build(child, wins[index], place, min)
  end
end

-- Capturing -----------------------------------------------------------------

-- These keep their size in cells when the screen changes.
local function keeps_cells(node, direction)
  return node[1] == "sessions" and direction == "row" or node[1] == "prompt" and direction == "col"
end

-- Turns the windows of the current tab page back into a tree, or nil when there is no panel.
function M.capture()
  local has_code = false
  local function convert(frame)
    if frame[1] == "leaf" then
      local win = frame[2]
      local panel = vim.w[win].abnormal_panel
      if not panel and vim.bo[api.nvim_win_get_buf(win)].buftype == "" then
        panel = "code"
      end
      if not panel or panel == "code" and has_code then
        return nil
      end
      has_code = has_code or panel == "code"
      local min = vim.w[win].abnormal_min or 0
      return { node = { panel, min = min > 0 and min or nil }, row = api.nvim_win_get_width(win), col = api.nvim_win_get_height(win) }
    end
    local direction, across = frame[1], frame[1] == "row" and "col" or "row"
    local children = {}
    for _, child in ipairs(frame[2]) do
      children[#children + 1] = convert(child)
    end
    if #children < 2 then
      return children[1]
    end
    local total, largest, other = #children - 1, 0, 0
    for _, child in ipairs(children) do
      total = total + child[direction]
      other = math.max(other, child[across])
      if not keeps_cells(child.node, direction) then
        largest = math.max(largest, child[direction])
      end
    end
    local node = { direction }
    for _, child in ipairs(children) do
      if keeps_cells(child.node, direction) then
        child.node.size = child[direction]
      elseif largest - child[direction] > 2 then
        -- The half cell makes the same screen give the same size again.
        child.node.size = (child[direction] + 0.5) / total
      end
      node[#node + 1] = child.node
    end
    return { node = node, [direction] = total, [across] = other }
  end
  local result = convert(vim.fn.winlayout())
  return result and result.node
end

return M
