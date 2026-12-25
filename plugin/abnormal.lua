-- Nothing under lua/abnormal is loaded until the command or the key is used.
if vim.g.loaded_abnormal then
  return
end
vim.g.loaded_abnormal = true

vim.api.nvim_create_user_command("Abnormal", function(command)
  require("abnormal").command(command.fargs, { command.line1, command.line2 })
end, {
  nargs = "*",
  range = true,
  complete = function(lead, line)
    if line:match("^%s*Abnormal%s+new%s") or line:match("^%s*Abnormal%s+open%s") then
      return vim.fn.getcompletion(lead, "dir")
    end
    local names = line:match("Abnormal%s+add%s") and require("abnormal").addable
      or vim.list_extend({ "new", "open", "add" }, require("abnormal.actions").ids())
    return vim.tbl_filter(function(name)
      return vim.startswith(name, lead)
    end, names)
  end,
  desc = "Open or leave the workspace. ':Abnormal new [dir]' starts a session, ':Abnormal open [dir]' goes to the last one",
})

vim.keymap.set("n", "<leader>jo", "<Cmd>Abnormal<CR>", { desc = "Open or leave abnormal.nvim" })
