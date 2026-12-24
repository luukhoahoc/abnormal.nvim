-- One shell per worktree. It keeps running while its window is closed.
local api = vim.api
local M = {}

local buffers = {}

function M.buffer(cwd)
  if not (buffers[cwd] and api.nvim_buf_is_valid(buffers[cwd])) then
    buffers[cwd] = api.nvim_create_buf(false, true)
    vim.bo[buffers[cwd]].bufhidden = "hide"
  end
  return buffers[cwd]
end

-- Starts the shell once its buffer has a window, so it gets the right size from the start.
function M.start(win, cwd)
  local buf = M.buffer(cwd)
  if vim.bo[buf].buftype == "terminal" then
    return
  end
  api.nvim_win_call(win, function()
    vim.fn.jobstart(vim.split(vim.o.shell, " ", { trimempty = true }), {
      term = true,
      cwd = cwd,
      on_exit = function()
        buffers[cwd] = nil
        vim.schedule(function()
          -- This also closes the window that shows it.
          pcall(api.nvim_buf_delete, buf, { force = true })
        end)
      end,
    })
  end)
end

function M.close(cwd)
  if buffers[cwd] and vim.bo[buffers[cwd]].buftype == "terminal" then
    vim.fn.jobstop(vim.b[buffers[cwd]].terminal_job_id)
  end
end

return M
