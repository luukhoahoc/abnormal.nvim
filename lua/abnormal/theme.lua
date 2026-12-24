-- Every colour is mixed from the active colorscheme.
local M = {}

-- Follows links by hand. With link = false, Neovim applies the winhighlight of the current window, and
-- this workspace gives Normal another colour in most of its windows.
local function color(group, key, fallback)
  local highlight = vim.api.nvim_get_hl(0, { name = group })
  while highlight.link do
    highlight = vim.api.nvim_get_hl(0, { name = highlight.link })
  end
  return highlight[key] or fallback
end

local function blend(from, to, amount)
  local result = 0
  for _, shift in ipairs({ 16, 8, 0 }) do
    local a = bit.band(bit.rshift(from, shift), 255)
    local b = bit.band(bit.rshift(to, shift), 255)
    result = result + bit.lshift(math.floor(a + (b - a) * amount + 0.5), shift)
  end
  return result
end

-- Some light colorschemes leave 'background' at dark, so the real colour decides when there is one.
local function is_dark()
  local bg = color("Normal", "bg")
  if not bg then
    return vim.o.background == "dark"
  end
  local red, green, blue = bit.rshift(bg, 16), bit.band(bit.rshift(bg, 8), 255), bit.band(bg, 255)
  return 0.299 * red + 0.587 * green + 0.114 * blue < 128
end

function M.apply()
  local dark = is_dark()
  local bg = color("Normal", "bg", dark and 0x1b1b22 or 0xf6f4ef)
  local fg = color("Normal", "fg", dark and 0xdcd7ba or 0x33312c)
  local blue = color("Function", "fg", 0x7e9cd8)
  local green = color("String", "fg", 0x98bb6c)
  local yellow = color("DiagnosticWarn", "fg", 0xff9e3b)
  local violet = color("Keyword", "fg", 0x957fb8)
  local red = color("DiagnosticError", "fg", 0xe82424)
  local side = blend(bg, 0x000000, dark and 0.28 or 0.05)
  local on_accent = dark and side or bg

  local groups = {
    AbSide = { bg = side, fg = fg },
    AbRaised = { bg = blend(bg, fg, 0.06), fg = fg },
    AbDim = { fg = blend(bg, fg, dark and 0.55 or 0.75) },
    AbStrong = { fg = fg, bold = true },
    AbBlue = { fg = blue },
    AbGreen = { fg = green },
    AbYellow = { fg = yellow },
    AbRed = { fg = red },
    AbHeading = { fg = violet, bold = true },
    AbInlineCode = { fg = green, bg = blend(bg, fg, 0.06) },
    AbUser = { bg = blend(bg, blue, 0.16) },
    AbCard = { bg = blend(bg, yellow, 0.13) },
    AbCode = { bg = blend(bg, fg, 0.05) },
    AbAdd = { bg = blend(bg, green, 0.17) },
    AbDelete = { bg = blend(bg, red, 0.17) },
    AbSelected = { bg = blend(side, blue, 0.32) },
    AbKey = { bg = yellow, fg = on_accent, bold = true },
    AbFull = { bg = red, fg = on_accent, bold = true },
    AbBar = { bg = blue, fg = on_accent, bold = true },
    AbBarNC = { bg = blend(bg, fg, 0.1), fg = blend(bg, fg, 0.65) },
    AbStatus = { bg = side, fg = blend(bg, fg, 0.65) },
    AbStatusMode = { bg = violet, fg = on_accent, bold = true },
    AbStatusKey = { bg = side, fg = fg, bold = true },
    AbStatusWait = { bg = side, fg = yellow, bold = true },
    AbStatusWork = { bg = side, fg = blue },
    AbSeparator = { bg = side, fg = side },
  }
  for name, value in pairs(groups) do
    vim.api.nvim_set_hl(0, name, value)
  end
end

return M
