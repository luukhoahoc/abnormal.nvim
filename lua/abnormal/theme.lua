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

local function luminance(rgb)
  local result = 0
  for shift, weight in pairs({ [16] = 0.2126, [8] = 0.7152, [0] = 0.0722 }) do
    local channel = bit.band(bit.rshift(rgb, shift), 255) / 255
    result = result + weight * (channel <= 0.03928 and channel / 12.92 or ((channel + 0.055) / 1.055) ^ 2.4)
  end
  return result
end

local function contrast(one, other)
  local a, b = luminance(one), luminance(other)
  return (math.max(a, b) + 0.05) / (math.min(a, b) + 0.05)
end

-- WCAG asks for this much between small text and what is behind it.
local enough_contrast = 4.5

-- Moves a colour towards another one in small steps, until it can be read on every one of these backgrounds.
local function readable(from, to, backgrounds)
  for step = 0, 20 do
    local result = blend(from, to, step / 20)
    local is_readable = vim.iter(backgrounds):all(function(background)
      return contrast(result, background) >= enough_contrast
    end)
    if is_readable then
      return result
    end
  end
  return to
end

-- The first of these colours that can be read on the accent. Black or white always can.
local function text_on(accent, preferred, fg)
  return vim.iter({ preferred, fg, 0x000000, 0xffffff }):find(function(candidate)
    return contrast(candidate, accent) >= enough_contrast
  end)
end

-- Shows through when the colorscheme has no background of its own. nil until the terminal has answered.
local terminal_background

-- Some light colorschemes leave 'background' at dark, so the real colour decides when there is one.
local function is_dark()
  local bg = color("Normal", "bg", terminal_background)
  if not bg then
    return vim.o.background == "dark"
  end
  local red, green, blue = bit.rshift(bg, 16), bit.band(bit.rshift(bg, 8), 255), bit.band(bg, 255)
  return 0.299 * red + 0.587 * green + 0.114 * blue < 128
end

function M.apply()
  local dark = is_dark()
  local bg = color("Normal", "bg", terminal_background or dark and 0x1b1b22 or 0xf6f4ef)
  local fg = color("Normal", "fg", dark and 0xdcd7ba or 0x33312c)
  local blue = color("Function", "fg", 0x7e9cd8)
  local green = color("String", "fg", 0x98bb6c)
  local yellow = color("DiagnosticWarn", "fg", 0xff9e3b)
  local violet = color("Keyword", "fg", 0x957fb8)
  local red = color("DiagnosticError", "fg", 0xe82424)
  local side = blend(bg, 0x000000, dark and 0.28 or 0.05)
  local on_accent = dark and side or bg
  local raised, bar = blend(bg, fg, 0.06), blend(bg, fg, 0.1)
  local selected = blend(side, blue, dark and 0.28 or 0.2)
  local user, card = blend(bg, blue, 0.16), blend(bg, yellow, 0.13)
  local added, deleted = blend(bg, green, 0.17), blend(bg, red, 0.17)

  -- Black and white keep more of the hue than the text colour does.
  local far = dark and 0xffffff or 0x000000
  local surfaces = { bg, side, raised }
  local dim = readable(blend(bg, fg, 0.55), fg, { bg, side, raised, selected, card, added, deleted })
  local blue_text, green_text = readable(blue, far, { bg, side, raised, user }), readable(green, far, surfaces)
  local yellow_text, red_text = readable(yellow, far, { bg, side, raised, card }), readable(red, far, surfaces)
  local violet_text, bar_text = readable(violet, far, { bg, side }), readable(blend(bg, fg, 0.65), fg, { bar, side })

  local groups = {
    AbSide = { bg = side, fg = fg },
    AbRaised = { bg = raised, fg = fg },
    AbDim = { fg = dim },
    AbStrong = { fg = fg, bold = true },
    AbBlue = { fg = blue_text },
    AbGreen = { fg = green_text },
    AbYellow = { fg = yellow_text },
    AbRed = { fg = red_text },
    AbHeading = { fg = violet_text, bold = true },
    AbInlineCode = { fg = green_text, bg = raised },
    AbUser = { bg = user },
    AbCard = { bg = card },
    AbCode = { bg = blend(bg, fg, 0.05) },
    AbAdd = { bg = added },
    AbDelete = { bg = deleted },
    AbSelected = { bg = selected },
    AbKey = { bg = yellow, fg = text_on(yellow, on_accent, fg), bold = true },
    AbFull = { bg = red, fg = text_on(red, on_accent, fg), bold = true },
    AbBar = { bg = blue, fg = text_on(blue, on_accent, fg), bold = true },
    AbBarNC = { bg = bar, fg = bar_text },
    AbStatus = { bg = side, fg = bar_text },
    AbStatusMode = { bg = violet, fg = text_on(violet, on_accent, fg), bold = true },
    AbStatusKey = { bg = side, fg = fg, bold = true },
    AbStatusWait = { bg = side, fg = yellow_text, bold = true },
    AbStatusWork = { bg = side, fg = blue_text },
    AbSeparator = { bg = side, fg = side },
    -- Only the line beside a chat is drawn. The one below it looks like the chat.
    AbChatSeparator = { fg = side },
  }
  for name, value in pairs(groups) do
    vim.api.nvim_set_hl(0, name, value)
  end
end

-- The answer looks like "rgb:1f1f/1f1f/2828".
function M.use_terminal_background(response)
  local red, green, blue = response:match("^\27%]11;rgba?:(%x%x)%x*/(%x%x)%x*/(%x%x)")
  local answer = red and tonumber(red .. green .. blue, 16)
  if answer and answer ~= terminal_background then
    terminal_background = answer
    M.apply()
  end
end

function M.ask_terminal()
  if vim.api.nvim_ui_send then
    vim.api.nvim_ui_send("\27]11;?\27\\")
  end
end

return M
