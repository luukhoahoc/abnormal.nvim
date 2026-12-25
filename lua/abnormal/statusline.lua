local actions = require("abnormal.actions")
local layout = require("abnormal.layout")
local store = require("abnormal.store")
local view = require("abnormal.view")

local M = {}

-- The workspace replaces Normal mode. Other modes keep the names Vim users know.
local modes = { i = "INSERT", v = "VISUAL", V = "VISUAL LINE", ["\22"] = "VISUAL BLOCK", c = "COMMAND", R = "REPLACE", t = "TERMINAL" }

local writing_hints = { { "<CR>", "send" }, { "<C-j>", "new line" } }
local palette_hints = { { "<CR>", "open" }, { "<C-n> <C-p>", "move" }, { "<Esc>", "close" } }
local terminal_hints = { { "i", "type" } }

local function hints_for(mode)
  local panel = vim.w.abnormal_panel
  if vim.bo.filetype == "abnormal-palette-input" then
    return palette_hints
  elseif panel == "prompt" and mode == "INSERT" then
    return writing_hints
  elseif mode == "TERMINAL" then
    return {}
  elseif panel == "terminal" then
    return terminal_hints
  end
  return actions.hints(panel, view.current and view.current.state)
end

-- The keys that open the list of actions. They start with the way out of a mode that would type them as text.
local function actions_key(mode)
  local way_out = mode == "INSERT" and "<Esc> " or mode == "TERMINAL" and "<C-\\><C-n> " or ""
  return way_out .. actions.label_of("palette")
end

-- What happens to the agents when the terminal closes.
local function host()
  return vim.env.HERDR_ENV and "in herdr" or vim.env.TMUX and "in tmux" or vim.g.abnormal_server and "keeps running" or "stops when the terminal closes"
end

-- parts are { text, highlight }. Returns the text for 'statusline' and its width.
local function styled(parts)
  local text, width = "", 0
  for _, part in ipairs(parts) do
    text = text .. "%#" .. part[2] .. "#" .. part[1]:gsub("%%", "%%%%")
    width = width + vim.fn.strdisplaywidth(part[1])
  end
  return text, width
end

function M.render()
  local mode = modes[vim.fn.mode()] or modes[vim.fn.mode():sub(1, 1)] or "ABNORMAL"
  local waiting, working = store.count("waiting"), store.count("working")
  local left = { { " -- " .. mode .. " -- ", "AbStatusMode" }, { " " .. layout.current, "AbStatusKey" } }
  if waiting > 0 then
    vim.list_extend(left, { { "  ● " .. waiting .. " needs you ", "AbStatusWait" }, { actions.label_of("next"), "AbStatusKey" } })
  end
  if working > 0 then
    left[#left + 1] = { "  ◆ " .. working .. " working", "AbStatusWork" }
  end
  local right = { { "  " .. actions_key(mode), "AbStatusKey" }, { " actions ", "AbStatus" } }

  -- The rest is shown as far as there is room.
  local left_text, left_width = styled(left)
  local right_text, right_width = styled(right)
  local room = vim.o.columns - left_width - right_width
  local hints = ""
  for _, hint in ipairs(hints_for(mode)) do
    local text, width = styled({ { "  " .. hint[1], "AbStatusKey" }, { " " .. hint[2], "AbStatus" } })
    if width > room then
      break
    end
    hints, room = hints .. text, room - width
  end
  local host_text, host_width = styled({ { "  " .. host(), "AbStatus" } })
  return left_text .. (host_width < room and host_text or "") .. "%#AbStatus#%=" .. hints .. right_text
end

return M
