require("helpers")
local theme = require("abnormal.theme")

local function contrast(one, other)
  local function luminance(rgb)
    local function channel(shift)
      local value = bit.band(bit.rshift(rgb, shift), 255) / 255
      return value <= 0.03928 and value / 12.92 or ((value + 0.055) / 1.055) ^ 2.4
    end
    return 0.2126 * channel(16) + 0.7152 * channel(8) + 0.0722 * channel(0)
  end
  local a, b = luminance(one), luminance(other)
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
end

local function highlight(name)
  return vim.api.nvim_get_hl(0, { name = name })
end

-- Small text can be read with every colorscheme, on each background where it appears.
for _, scheme in ipairs({ "default", "habamax", "retrobox", "morning", "shine", "peachpuff", "zaibatsu" }) do
  for _, background in ipairs({ "dark", "light" }) do
    vim.o.background = background
    vim.cmd.colorscheme(scheme)
    theme.apply()
    local places = { AbSide = { "AbDim", "AbBlue", "AbGreen", "AbYellow", "AbRed", "AbHeading" }, AbSelected = { "AbDim" }, AbCard = { "AbDim", "AbYellow" }, AbUser = { "AbBlue" }, AbAdd = { "AbDim" }, AbDelete = { "AbDim" } }
    for behind, names in pairs(places) do
      for _, name in ipairs(names) do
        local ratio = contrast(highlight(name).fg, highlight(behind).bg)
        -- Grey text cannot be easier to read than the normal text of the colorscheme.
        local best = name == "AbDim" and contrast(highlight("AbStrong").fg, highlight(behind).bg) or 4.5
        assert(ratio >= math.min(4.5, best) - 0.01, ("%s %s: %s on %s is %.2f"):format(scheme, background, name, behind, ratio))
      end
    end
    for _, name in ipairs({ "AbBar", "AbBarNC", "AbKey", "AbFull", "AbStatus", "AbStatusMode" }) do
      local group = highlight(name)
      local ratio = contrast(group.fg, group.bg)
      assert(ratio >= 4.5, ("%s %s: %s is %.2f"):format(scheme, background, name, ratio))
    end
  end
end

-- Without a background in the colorscheme, the one of the terminal decides.
vim.cmd.colorscheme("default")
vim.api.nvim_set_hl(0, "Normal", { fg = 0x545464 })
theme.use_terminal_background("\27]11;rgb:f2f2/ecec/bcbc")
assert(highlight("AbSide").bg == 0xe6e0b3, ("%x"):format(highlight("AbSide").bg))
theme.use_terminal_background("\27P1$r0m")
assert(highlight("AbSide").bg == 0xe6e0b3, "other answers change nothing")
