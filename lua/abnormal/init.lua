local M = {}

-- What ":Abnormal add" can put into the prompt.
M.addable = { "place", "file", "problems" }

function M.setup(options)
  require("abnormal.config").setup(options)
end

-- range is { first, last }, the lines the command was given or the one under the cursor.
function M.command(arguments, range)
  local workspace = require("abnormal.workspace")
  if arguments[1] == nil then
    workspace.toggle()
  elseif arguments[1] == "new" then
    workspace.new_session({ cwd = arguments[2] })
  elseif arguments[1] == "open" then
    workspace.open(arguments[2])
  elseif arguments[1] == "add" then
    local what = arguments[2] or "place"
    if vim.list_contains(M.addable, what) then
      workspace.add(what, range[1], range[2])
    else
      vim.notify("abnormal.nvim: cannot add " .. what, vim.log.levels.ERROR)
    end
  elseif not require("abnormal.actions").run(arguments[1]) then
    vim.notify("abnormal.nvim: unknown command " .. arguments[1], vim.log.levels.ERROR)
  end
end

return M
