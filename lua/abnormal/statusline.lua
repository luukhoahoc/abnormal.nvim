local layout = require("abnormal.layout")
local store = require("abnormal.store")

local M = {}

-- The workspace replaces Normal mode. Other modes keep the names Vim users know.
local modes = { i = "INSERT", v = "VISUAL", V = "VISUAL LINE", ["\22"] = "VISUAL BLOCK", c = "COMMAND", R = "REPLACE", t = "TERMINAL" }

local hints = {
  sessions = "<CR> open  n new  w worktree  s group  x close  D delete worktree",
  chat = "i write  1 2 3 answer  <CR> details  [[ ]] turns",
  prompt = "<CR> send  i write  1 2 3 answer  <C-c> stop",
  terminal = "i type  Space jt close",
}
local writing_hint = "<CR> send  <C-j> new line  <Esc> leave the prompt"
local shell_hint = "<C-\\><C-n> back to ABNORMAL"

function M.render()
  local mode = modes[vim.fn.mode()] or modes[vim.fn.mode():sub(1, 1)] or "ABNORMAL"
  local waiting, working = store.count("waiting"), store.count("working")
  local wide = vim.o.columns >= 140
  local panel = vim.w.abnormal_panel
  local hint = panel == "prompt" and mode == "INSERT" and writing_hint or mode == "TERMINAL" and shell_hint or hints[panel] or ""
  local host = vim.env.HERDR_ENV and "in herdr" or vim.env.TMUX and "in tmux" or "not in tmux or herdr"
  return table.concat({
    "%#AbStatusMode# -- " .. mode .. " -- ",
    "%#AbStatusKey# " .. layout.current:gsub("%%", "%%%%") .. " %#AbStatus# " .. (wide and host or ""),
    waiting > 0 and "  %#AbStatusWait#● " .. waiting .. " needs you" or "",
    working > 0 and "  %#AbStatusWork#▸ " .. working .. " working" or "",
    "%#AbStatus#%=" .. (wide and hint or "") .. "  %#AbStatusKey#Space jo%#AbStatus# leave ",
  })
end

return M
