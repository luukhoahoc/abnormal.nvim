-- The text above each panel.
local blocks = require("abnormal.blocks")
local sidebar = require("abnormal.sidebar")

local M = {}

local function escape(text)
  return (text:gsub("%%", "%%%%"))
end

local function thousands(count)
  if count >= 1000000 then
    return ("%.3gM"):format(count / 1000000)
  end
  return count >= 1000 and math.floor(count / 1000 + 0.5) .. "k" or tostring(count)
end

local function titled(left, title, right, width)
  local room = width - vim.fn.strdisplaywidth(left .. right) - 5
  return (" %s%s%%=%s "):format(left, escape(blocks.shorten(title, room)), escape(right))
end

local function prompt(session, width)
  local rule = session.permission == "ask" and "asks first" or "own rules"
  local usage = ""
  if session.usage and session.usage.size then
    usage = "  " .. thousands(session.usage.used or 0) .. " / " .. thousands(session.usage.size)
  end
  return titled("To ", session.title, session.agent .. "  " .. rule .. usage, width)
end

local texts = {
  chat = function(session, width)
    return titled(sidebar.icon(session) .. " ", session.title, session.agent .. "  " .. sidebar.place(session), width)
  end,
  prompt = prompt,
  changes = function(session, width)
    return titled("", "Changes", session.branch or "", width)
  end,
  terminal = function(session, width)
    return titled("", "Terminal", sidebar.place(session), width)
  end,
}
local titles = { sessions = "Sessions", chat = "Chat", prompt = "Prompt", changes = "Changes", terminal = "Terminal", browser = "Browser" }

-- session may be nil. Returns nil for panels without a bar.
function M.text(panel, session, width)
  if session and texts[panel] then
    return texts[panel](session, width)
  end
  return titles[panel] and " " .. titles[panel]
end

return M
