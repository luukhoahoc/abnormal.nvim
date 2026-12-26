-- The text above each panel.
local blocks = require("abnormal.blocks")
local browser = require("abnormal.browser")
local page_notes = require("abnormal.page_notes")
local permissions = require("abnormal.permissions")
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

-- right is text, or a list of { text, highlight }.
local function titled(left, title, right, width)
  local parts = type(right) == "table" and right or { { right } }
  local plain, styled = "", ""
  for _, part in ipairs(parts) do
    plain = plain .. part[1]
    styled = styled .. (part[2] and "%#" .. part[2] .. "#" .. escape(part[1]) .. "%*" or escape(part[1]))
  end
  local room = width - vim.fn.strdisplaywidth(left .. plain) - 5
  return (" %s%s%%=%s "):format(left, escape(blocks.shorten(title, room)), styled)
end

local function permission(session)
  local label = permissions.labels[session.permission]
  if session.permission == "full" then
    return { " " .. label .. " ", "AbFull" }
  end
  return { " " .. label .. " " }
end

-- A narrower panel leaves out the worktree and the model, so that its title can be read.
local place_width = 72

local texts = {
  chat = function(session, width)
    local right = { { session.agent .. " " }, permission(session) }
    if width >= place_width then
      right[3] = { " " .. sidebar.place(session) }
    end
    return titled(sidebar.icon(session) .. " ", session.title, right, width)
  end,
  prompt = function(session, width)
    local usage = ""
    if session.usage and session.usage.size then
      usage = " " .. thousands(session.usage.used or 0) .. " / " .. thousands(session.usage.size)
    end
    local model = width >= place_width and session.model and session.model .. " " or ""
    return titled("To ", session.title, { { session.agent .. " " }, { model }, permission(session), { usage } }, width)
  end,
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
  if panel == "browser" and browser.url ~= "" then
    local path = browser.url:match("^file://(.*)")
    local address = path and vim.fn.fnamemodify(path, ":~") or browser.url:gsub("^https?://", "")
    local count = page_notes.count()
    local notes = count > 0 and count .. (count == 1 and " note" or " notes") or ""
    return titled("", address, browser.loading and "loading" or notes, width)
  elseif session and texts[panel] then
    return texts[panel](session, width)
  end
  return titles[panel] and " " .. titles[panel]
end

return M
