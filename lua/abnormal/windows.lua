-- Finds and styles the windows of the workspace tab page.
--
-- Window variables:
--   abnormal_panel    which panel the window holds
--   abnormal_buffer   the buffer that belongs in it, except for code
--   abnormal_min      columns the screen needs to show it
--   abnormal_session  id of the session in a chat window
local api = vim.api
local M = { tab = nil }

local backgrounds = { chat = "Normal", blank = "Normal", prompt = "AbRaised" }
local margins = { prompt = "  ", terminal = "  " }
local bar_highlights = "WinBar:AbBar,WinBarNC:AbBarNC,"
local separator = "WinSeparator:AbSeparator"
local chat_separator = "WinSeparator:AbChatSeparator"
M.statusline = "%!v:lua.require'abnormal.statusline'.render()"

local panel_options = {
  statusline = M.statusline,
  fillchars = "vert:█,horiz: ,horizup:█,horizdown:█,vertleft:█,vertright:█,verthoriz:█,eob: ,lastline:.",
  number = false,
  relativenumber = false,
  signcolumn = "no",
  foldcolumn = "0",
  foldenable = false,
  colorcolumn = "",
  cursorline = false,
  list = false,
  spell = false,
  wrap = true,
  linebreak = true,
  breakindent = true,
  breakindentopt = "list:-1",
  conceallevel = 0,
}

function M.is_visible()
  return M.tab ~= nil and api.nvim_tabpage_is_valid(M.tab) and api.nvim_get_current_tabpage() == M.tab
end

-- In screen order: left to right, top to bottom.
function M.list(panel)
  if not M.tab or not api.nvim_tabpage_is_valid(M.tab) then
    return {}
  end
  return vim.tbl_filter(function(win)
    return vim.w[win].abnormal_panel == panel
  end, api.nvim_tabpage_list_wins(M.tab))
end

function M.find(panel)
  return M.list(panel)[1]
end

function M.focus(panel)
  local win = M.find(panel)
  if win then
    api.nvim_set_current_win(win)
  end
  return win
end

local function set_options(win, options)
  for name, value in pairs(options) do
    api.nvim_set_option_value(name, value, { scope = "local", win = win })
  end
end

function M.show(win, buf, panel)
  vim.w[win].abnormal_panel = panel
  vim.w[win].abnormal_buffer = buf
  api.nvim_win_set_buf(win, buf)
  local background = backgrounds[panel] or "AbSide"
  set_options(win, panel_options)
  set_options(win, {
    winhighlight = ("Normal:%s,EndOfBuffer:%s,LineNr:%s,CursorLineNr:%s,CursorLine:AbSelected,"):format(background, background, background, background)
      .. bar_highlights
      .. (background == "Normal" and chat_separator or separator),
    statuscolumn = margins[panel] or "",
    winfixwidth = panel == "sessions",
    winfixheight = panel == "prompt",
  })
end

-- Gives a window the user's own options back.
function M.reset(win)
  local options = { winbar = "", winhighlight = "", statuscolumn = "", winfixwidth = false, winfixheight = false }
  for name in pairs(options) do
    options[name] = api.nvim_get_option_value(name, { scope = "global" })
  end
  for name in pairs(panel_options) do
    options[name] = api.nvim_get_option_value(name, { scope = "global" })
  end
  set_options(win, options)
end

-- A normal window for the user's files, with the bars of the workspace.
function M.style_code(win)
  M.reset(win)
  set_options(win, { statusline = M.statusline, winbar = " %f %m", winhighlight = bar_highlights .. separator })
end

function M.show_code(win, buf)
  vim.w[win].abnormal_panel = "code"
  vim.w[win].abnormal_buffer = nil
  api.nvim_win_set_buf(win, buf)
  M.style_code(win)
end

-- Neovim copies window options to other windows that show the same file later.
function M.has_our_style(win)
  return vim.wo[win].winhighlight:find("AbBar", 1, true) ~= nil
end

return M
