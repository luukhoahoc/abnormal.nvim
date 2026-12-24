local actions = require("abnormal.actions")
local layout = require("abnormal.layout")
local store = require("abnormal.store")

local M = {}

-- The workspace replaces Normal mode. Other modes keep the names Vim users know.
local modes = { i = "INSERT", v = "VISUAL", V = "VISUAL LINE", ["\22"] = "VISUAL BLOCK", c = "COMMAND", R = "REPLACE", t = "TERMINAL" }

local writing_hint = "<CR> send  <C-j> new line  <Esc> leave the prompt"
local shell_hint = "<C-\\><C-n> back to ABNORMAL"

function M.render()
  local mode = modes[vim.fn.mode()] or modes[vim.fn.mode():sub(1, 1)] or "ABNORMAL"
  local waiting, working = store.count("waiting"), store.count("working")
  local wide = vim.o.columns >= 140
  local panel = vim.w.abnormal_panel
  local hint = panel == "prompt" and mode == "INSERT" and writing_hint or mode == "TERMINAL" and shell_hint or panel == "terminal" and "i type" or actions.hint(panel)
  local host = vim.env.HERDR_ENV and "in herdr" or vim.env.TMUX and "in tmux" or vim.g.abnormal_server and "keeps running" or "ends with the terminal"
  return table.concat({
    "%#AbStatusMode# -- " .. mode .. " -- ",
    "%#AbStatusKey# " .. layout.current:gsub("%%", "%%%%") .. " %#AbStatus# " .. (wide and host or ""),
    waiting > 0 and "  %#AbStatusWait#● " .. waiting .. " needs you %#AbStatusKey#" .. actions.label_of("next") or "",
    working > 0 and "  %#AbStatusWork#▸ " .. working .. " working" or "",
    "%#AbStatus#%=" .. (wide and hint or "") .. "  %#AbStatusKey#" .. actions.label_of("palette") .. "%#AbStatus# actions ",
  })
end

return M
