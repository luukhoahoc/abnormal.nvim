local M = {}

local plugin_root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2)))))

M.defaults = {
  agent = "omp",
  -- "agent" keeps the agent's own rules, "ask" makes it ask before every step.
  permission = "agent",
  agents = {
    omp = {
      command = "omp",
      args = { "acp" },
      ask_args = { "--config=" .. plugin_root .. "/agents/omp-ask.yml", "acp" },
      -- Sent once after the first answer, because omp names a session only when asked. false turns it off.
      title_command = "/rename",
    },
  },
  -- Called when a session that is not on screen needs you or ends.
  notify = function(message)
    vim.notify(("%s. %s goes there"):format(message, require("abnormal.actions").label_of("next")))
  end,
  -- Where a new worktree goes. root is the folder of the main worktree.
  worktree_path = function(root, branch)
    return root .. "-" .. branch:gsub("/", "-")
  end,
  -- The layout to start with.
  layout = "Cockpit",
  -- Your own layouts, { name = "Review", tree = { "row", { "changes" }, { "chat", size = 0.4 } } }.
  -- One with the name of a built-in layout replaces it. See lua/abnormal/layout.lua for size and min.
  layouts = {},
  -- Extra options for agentic.nvim.
  agentic = {},
}

M.options = vim.deepcopy(M.defaults)

function M.setup(options)
  M.options = vim.tbl_deep_extend("force", vim.deepcopy(M.defaults), options or {})
end

return M
