local M = {}

function M.setup(options)
  require("abnormal.config").setup(options)
end

function M.command(arguments)
  local workspace = require("abnormal.workspace")
  if arguments[1] == nil then
    workspace.toggle()
  elseif arguments[1] == "new" then
    workspace.new_session({ cwd = arguments[2] })
  elseif arguments[1] == "open" then
    workspace.open(arguments[2])
  elseif not require("abnormal.actions").run(arguments[1]) then
    vim.notify("abnormal.nvim: unknown command " .. arguments[1], vim.log.levels.ERROR)
  end
end

return M
