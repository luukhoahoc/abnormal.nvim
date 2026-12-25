-- Live pictures of a page. Chromium sends one whenever the page changes, over a WebSocket on this computer
-- (Chrome DevTools Protocol), so nobody has to ask for screenshots.
local buffers = require("string.buffer")

local M = {}

local Screencast = {}
Screencast.__index = Screencast

local text_frame, close_frame, ping_frame, pong_frame = 1, 8, 9, 10

-- Clients must mask what they send. A mask of zeros leaves the text as it is.
local no_mask = "\0\0\0\0"

function Screencast:write(kind, payload)
  local length = #payload
  local size = length < 126 and string.char(128 + length) or string.char(128 + 126, math.floor(length / 256), length % 256)
  self.socket:write(string.char(128 + kind) .. size .. no_mask .. payload)
end

function Screencast:send(method, params)
  self.last_id = self.last_id + 1
  self:write(text_frame, vim.json.encode({ id = self.last_id, method = method, params = params }))
end

function Screencast:close()
  self.closed = true
  if not self.socket:is_closing() then
    self.socket:close()
  end
end

-- The connection ended by itself.
function Screencast:finish()
  if not self.closed then
    self:close()
    vim.schedule(self.on_end)
  end
end

-- Chromium waits for this before it sends many more pictures, so a slow terminal does not fall behind.
function Screencast:acknowledge(picture)
  if not self.closed then
    self:send("Page.screencastFrameAck", { sessionId = picture.sessionId })
  end
end

-- Only the newest picture is drawn when they arrive faster than Neovim can draw.
function Screencast:receive(picture)
  if self.waiting then
    self:acknowledge(self.waiting)
    self.waiting = picture
    return
  end
  self.waiting = picture
  vim.schedule(function()
    local newest = self.waiting
    self.waiting = nil
    if not self.closed then
      self.on_picture(newest.data)
      self:acknowledge(newest)
    end
  end)
end

-- Takes one frame out of the received bytes. Returns nil when it has not arrived completely.
function Screencast:next_frame()
  local bytes, available = self.received:ref()
  if available < 2 then
    return nil
  end
  local length, start = bytes[1], 2
  local length_bytes = length == 126 and 2 or length == 127 and 8 or 0
  if available < start + length_bytes then
    return nil
  end
  if length_bytes > 0 then
    length = 0
    for index = start, start + length_bytes - 1 do
      length = length * 256 + bytes[index]
    end
    start = start + length_bytes
  end
  if available < start + length then
    return nil
  end
  local is_last, kind = bytes[0] >= 128, bytes[0] % 16
  self.received:skip(start)
  return { is_last = is_last, kind = kind, payload = self.received:get(length) }
end

function Screencast:read_frames()
  for frame in self.next_frame, self do
    if frame.kind == close_frame then
      self:finish()
      return
    elseif frame.kind == ping_frame then
      self:write(pong_frame, frame.payload)
    elseif frame.kind ~= pong_frame then
      -- A long message may come in several frames.
      self.message = self.message .. frame.payload
      if frame.is_last then
        local message = vim.json.decode(self.message)
        self.message = ""
        if message.method == "Page.screencastFrame" then
          self:receive(message.params)
        end
      end
    end
  end
end

-- The connection starts as an ordinary HTTP request.
function Screencast:read_greeting()
  local greeting = self.received:tostring()
  local _, stop = greeting:find("\r\n\r\n", 1, true)
  if not stop then
    return
  elseif not greeting:find("^HTTP/1.1 101") then
    self:finish()
    return
  end
  self.received:skip(stop)
  self.is_open = true
  self:send("Page.startScreencast", { format = "png" })
end

-- address is the WebSocket of one page. Calls on_picture(png) with the picture as base64, and on_end() when
-- the page or the browser is gone. close() ends it without a call.
function M.start(address, on_picture, on_end)
  local host, port, path = address:match("^ws://([%d.]+):(%d+)(/.*)$")
  local self = setmetatable({
    socket = vim.uv.new_tcp(),
    received = buffers.new(),
    message = "",
    last_id = 0,
    on_picture = on_picture,
    on_end = on_end,
  }, Screencast)
  if not host then
    self:finish()
    return self
  end
  self.socket:connect(host, tonumber(port), function(problem)
    if problem then
      self:finish()
      return
    end
    self.socket:read_start(function(read_problem, bytes)
      if read_problem or not bytes then
        self:finish()
        return
      end
      self.received:put(bytes)
      if not self.is_open then
        self:read_greeting()
      end
      if self.is_open and not self.closed then
        self:read_frames()
      end
    end)
    self.socket:write(table.concat({
      "GET " .. path .. " HTTP/1.1",
      "Host: " .. host .. ":" .. port,
      "Upgrade: websocket",
      "Connection: Upgrade",
      "Sec-WebSocket-Key: " .. vim.base64.encode(vim.uv.random(16)),
      "Sec-WebSocket-Version: 13",
      "",
      "",
    }, "\r\n"))
  end)
  return self
end

return M
