-- What an agent may do without asking. Each agent has its own way to switch, described in config.lua.
local config = require("abnormal.config")

local M = {}

M.order = { "agent", "ask", "full" }

M.labels = { agent = "own rules", ask = "asks first", full = "FULL ACCESS" }

-- How to get the agent into this mode, or nil when the agent or the mode is not known.
function M.rule(agent, permission)
  return vim.tbl_get(config.options.agents, agent, "permissions", permission)
end

function M.default(agent)
  return config.options.agents[agent].permission or config.options.permission
end

function M.next(agent, permission)
  local index = vim.fn.index(M.order, permission) + 1
  repeat
    index = index % #M.order + 1
  until M.rule(agent, M.order[index])
  return M.order[index]
end

return M
