-- Nothing under lua/abnormal is loaded until the command or the key is used.
if vim.g.loaded_abnormal then
  return
end
vim.g.loaded_abnormal = true

vim.api.nvim_create_user_command("Abnormal", function(command)
  require("abnormal").command(command.fargs)
end, {
  nargs = "*",
  complete = function(_, line)
    return line:match("^%s*Abnormal%s+new%s") and vim.fn.getcompletion("", "dir") or { "new" }
  end,
  desc = "Open or leave the workspace. ':Abnormal new [dir]' starts a session",
})

vim.keymap.set("n", "<leader>jo", "<Cmd>Abnormal<CR>", { desc = "Open or leave abnormal.nvim" })
