-- Tells the user when a session that is not on screen finishes or needs an answer.
local config = require("abnormal.config")

local M = {}

local focused = true

local texts = { waiting = "needs you", done = "is done", error = "failed" }

-- Asks the terminal for a desktop notification. herdr sends its own from the state in herdr.lua.
local function notify_desktop(message)
  if vim.env.HERDR_ENV or not vim.api.nvim_ui_send then
    return
  end
  local sequence = "\27]9;" .. message:gsub("%c", " ") .. "\27\\"
  if vim.env.TMUX then
    sequence = "\27Ptmux;" .. sequence:gsub("\27", "\27\27") .. "\27\\"
  end
  vim.api.nvim_ui_send(sequence)
end

-- Returns true when the session is out of sight and the state is news.
function M.state_changed(session, is_on_screen)
  local text = texts[session.state]
  if not text or is_on_screen and focused then
    return false
  end
  local message = ("%s %s"):format(session.title, text)
  if not is_on_screen then
    config.options.notify(message, session)
  end
  if not focused then
    notify_desktop(message)
  end
  return not is_on_screen
end

function M.watch_focus()
  vim.api.nvim_create_autocmd({ "FocusGained", "FocusLost" }, {
    group = vim.api.nvim_create_augroup("abnormal_focus", { clear = true }),
    callback = function(event)
      focused = event.event == "FocusGained"
    end,
  })
end

return M
