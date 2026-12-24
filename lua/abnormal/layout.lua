-- A layout is plain data: { "row" | "col", child, child, ... } where a child is { panel } or another tree.
--   size  cells, or a share of the parent when it is below 1
--   min   leave the panel out when the screen has fewer columns than this
local M = {}

local api = vim.api

M.cockpit = {
  "row",
  { "sessions", size = 34, min = 120 },
  { "col", { "chat" }, { "prompt", size = 5 } },
  { "changes", size = 0.33, min = 150 },
}

local function is_branch(node)
  return node[1] == "row" or node[1] == "col"
end

local function visible_children(node)
  local children = {}
  for index = 2, #node do
    if vim.o.columns >= (node[index].min or 0) then
      children[#children + 1] = node[index]
    end
  end
  return children
end

local function cells(size, total)
  return size < 1 and math.floor(total * size) or size
end

-- Splits win into the tree and calls place(win, panel) for every leaf.
function M.build(node, win, place)
  if not is_branch(node) then
    place(win, node[1])
    return
  end
  local children = visible_children(node)
  local horizontal = node[1] == "row"
  local get = horizontal and api.nvim_win_get_width or api.nvim_win_get_height
  local set = horizontal and api.nvim_win_set_width or api.nvim_win_set_height
  local total = get(win)
  local fixed, flexible = 0, 0
  for _, child in ipairs(children) do
    fixed = fixed + (child.size and cells(child.size, total) or 0)
    flexible = flexible + (child.size and 0 or 1)
  end
  local share = math.floor((total - fixed - #children + 1) / math.max(flexible, 1))
  local wins = { win }
  for index = 2, #children do
    wins[index] = api.nvim_open_win(api.nvim_win_get_buf(win), false, { split = horizontal and "right" or "below", win = wins[index - 1] })
  end
  for index = 1, #children - 1 do
    local size = children[index].size
    set(wins[index], size and cells(size, total) or share)
  end
  for index, child in ipairs(children) do
    M.build(child, wins[index], place)
  end
end

return M
