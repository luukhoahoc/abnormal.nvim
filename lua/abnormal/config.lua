local M = {}

local plugin_root = vim.fs.dirname(vim.fs.dirname(vim.fs.dirname(vim.fs.abspath(debug.getinfo(1, "S").source:sub(2)))))

M.defaults = {
  agent = "omp",
  -- "agent" keeps the agent's own rules, "ask" makes it ask before every step, "full" never asks.
  -- An agent below can have its own default, for example agents = { codex = { permission = "ask" } }.
  permission = "agent",
  -- Each entry under permissions says how to switch: args replaces the arguments, mode is an ACP session mode.
  -- args may be a function that returns the list.
  agents = {
    omp = {
      command = "omp",
      args = { "acp" },
      permissions = {
        agent = {},
        ask = { args = { "--config=" .. plugin_root .. "/agents/omp-ask.yml", "acp" } },
        full = { args = { "--config=" .. plugin_root .. "/agents/omp-full.yml", "acp" } },
      },
      -- Sent once after the first answer, because omp names a session only when asked. false turns it off.
      title_command = "/rename",
    },
    claude = {
      command = "npx",
      args = { "-y", "@agentclientprotocol/claude-agent-acp@0.119.2" },
      permissions = { agent = {}, ask = { mode = "default" }, full = { mode = "bypassPermissions" } },
    },
    codex = {
      command = "npx",
      args = { "-y", "@agentclientprotocol/codex-acp@2.17.0" },
      permissions = { agent = {}, ask = { mode = "read-only" }, full = { mode = "agent-full-access" } },
    },
    agy = {
      command = "agy",
      -- One process per session, because a shared one keeps an old copy of a session that another process continued.
      args = { "acp", "--process-per-session" },
      permissions = {
        agent = {},
        ask = {
          args = function()
            return { "acp", "--process-per-session", "--gemini-dir", require("abnormal.agy").asking_folder() }
          end,
        },
        full = { args = { "acp", "--process-per-session", "--dangerously-skip-permissions" } },
      },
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
