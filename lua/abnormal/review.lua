-- Opens review.nvim, which shows the changes side by side, on the worktree of a session.
local M = {}

local wrapped
local watching

local function missing_plugins()
  return vim.tbl_filter(function(name)
    return not pcall(require, name)
  end, { "review", "codediff", "nui.popup" })
end

-- actions: on_comments(text) when the user exports, on_close() when the review is gone.
function M.open(session, actions)
  local missing = missing_plugins()
  if #missing > 0 then
    vim.notify("The side by side review needs review.nvim, codediff.nvim and nui.nvim. Missing: " .. table.concat(missing, ", "), vim.log.levels.WARN)
    return
  end
  -- This does nothing when the user has already set it up.
  require("review").setup({ export = { clipboard = false } })
  local export = require("review.config").get().export
  if wrapped ~= export then
    wrapped = export
    local user_hook = export.on_export
    export.on_export = function(markdown, comments)
      if user_hook then
        user_hook(markdown, comments)
      end
      if watching and vim.t.abnormal_review == watching.id then
        watching.actions.on_comments(markdown)
      end
    end
  end

  local before = vim.api.nvim_get_current_tabpage()
  require("review").open()
  local tab = vim.api.nvim_get_current_tabpage()
  if tab == before then
    -- Nothing to review, or a problem that codediff.nvim has already reported.
    return
  end
  watching = { id = session.id, actions = actions }
  vim.t[tab].abnormal_review = session.id
  vim.api.nvim_create_autocmd("TabClosed", {
    group = vim.api.nvim_create_augroup("abnormal_review", { clear = true }),
    callback = function()
      if vim.api.nvim_tabpage_is_valid(tab) then
        return false
      end
      vim.schedule(actions.on_close)
      return true
    end,
  })
end

return M
