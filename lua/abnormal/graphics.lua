-- Draws an image in a buffer with the kitty graphics protocol. The cells hold Unicode placeholders,
-- so windows can move, scroll and cover the image like any other text.
local api = vim.api
local M = {}

local namespace = api.nvim_create_namespace("abnormal_image")
local placeholder = vim.fn.nr2char(0x10EEEE)
local in_tmux = false
local detections = 0

-- The marks for row and column numbers, from the documentation of the protocol.
local marks = {}
for code in ([[
0305 030d 030e 0310 0312 033d 033e 033f 0346 034a 034b 034c 0350 0351 0352 0357 035b 0363 0364 0365
0366 0367 0368 0369 036a 036b 036c 036d 036e 036f 0483 0484 0485 0486 0487 0592 0593 0594 0595 0597
0598 0599 059c 059d 059e 059f 05a0 05a1 05a8 05a9 05ab 05ac 05af 05c4 0610 0611 0612 0613 0614 0615
0616 0617 0657 0658 0659 065a 065b 065d 065e 06d6 06d7 06d8 06d9 06da 06db 06dc 06df 06e0 06e1 06e2
06e4 06e7 06e8 06eb 06ec 0730 0732 0733 0735 0736 073a 073d 073f 0740 0741 0743 0745 0747 0749 074a
07eb 07ec 07ed 07ee 07ef 07f0 07f1 07f3 0816 0817 0818 0819 081b 081c 081d 081e 081f 0820 0821 0822
0823 0825 0826 0827 0829 082a 082b 082c 082d 0951 0953 0954 0f82 0f83 0f86 0f87 135d 135e 135f 17dd
193a 1a17 1a75 1a76 1a77 1a78 1a79 1a7a 1a7b 1a7c 1b6b 1b6d 1b6e 1b6f 1b70 1b71 1b72 1b73 1cd0 1cd1
1cd2 1cda 1cdb 1ce0 1dc0 1dc1 1dc3 1dc4 1dc5 1dc6 1dc7 1dc8 1dc9 1dcb 1dcc 1dd1 1dd2 1dd3 1dd4 1dd5
1dd6 1dd7 1dd8 1dd9 1dda 1ddb 1ddc 1ddd 1dde 1ddf 1de0 1de1 1de2 1de3 1de4 1de5 1de6 1dfe 20d0 20d1
20d4 20d5 20d6 20d7 20db 20dc 20e1 20e7 20e9 20f0 2cef 2cf0 2cf1 2de0 2de1 2de2 2de3 2de4 2de5 2de6
2de7 2de8 2de9 2dea 2deb 2dec 2ded 2dee 2def 2df0 2df1 2df2 2df3 2df4 2df5 2df6 2df7 2df8 2df9 2dfa
2dfb 2dfc 2dfd 2dfe 2dff a66f a67c a67d a6f0 a6f1 a8e0 a8e1 a8e2 a8e3 a8e4 a8e5 a8e6 a8e7 a8e8 a8e9
a8ea a8eb a8ec a8ed a8ee a8ef a8f0 a8f1 aab0 aab2 aab3 aab7 aab8 aabe aabf aac1 fe20 fe21 fe22 fe23
fe24 fe25 fe26 10a0f 10a38 1d185 1d186 1d187 1d188 1d189 1d1aa 1d1ab 1d1ac 1d1ad 1d242 1d243 1d244
]]):gmatch("%x+") do
  marks[#marks + 1] = vim.fn.nr2char(tonumber(code, 16))
end

-- Terminal -------------------------------------------------------------------

local function send(sequence)
  if in_tmux then
    sequence = "\27Ptmux;" .. sequence:gsub("\27", "\27\27") .. "\27\\"
  end
  api.nvim_ui_send(sequence)
end

local function ask_terminal(query, answer, timeout, done)
  local autocmd
  local function finish(found)
    if autocmd then
      api.nvim_del_autocmd(autocmd)
      autocmd = nil
      done(found)
    end
  end
  autocmd = api.nvim_create_autocmd("TermResponse", {
    callback = function(event)
      if event.data.sequence:find(answer, 1, true) then
        vim.schedule(function()
          finish(true)
        end)
      end
    end,
  })
  send(query)
  vim.defer_fn(function()
    finish(false)
  end, timeout)
end

-- Calls done(true) when the terminal can show images. Asks the terminal itself instead of reading $TMUX,
-- because a running Neovim can be attached again from another one. Only the last call gets an answer.
function M.detect(done)
  detections = detections + 1
  local detection = detections
  in_tmux = false
  ask_terminal("\27[>q", ">|tmux", 300, function(is_tmux)
    if detection ~= detections then
      return
    end
    in_tmux = is_tmux
    ask_terminal("\27_Gi=4242,s=1,v=1,a=q,t=d,f=24;AAAA\27\\", "_Gi=4242;OK", 1200, function(supported)
      if detection == detections then
        done(supported)
      end
    end)
  end)
end

local ffi = require("ffi")
ffi.cdef("typedef struct { unsigned short row, col, xpixel, ypixel; } abnormal_winsize; int ioctl(int, unsigned long, ...);")

-- Width and height of a cell in pixels. A Neovim server has no terminal, so this asks the one of the attached client.
function M.cell_size()
  local ui = api.nvim_list_uis()[1]
  local pid = ui and vim.tbl_get(api.nvim_get_chan_info(ui.chan), "client", "attributes", "pid")
  local tty = pid and vim.trim(vim.system({ "ps", "-o", "tty=", "-p", tostring(pid) }, { text = true }):wait().stdout)
  local file = tty and vim.uv.fs_open("/dev/" .. tty, "r", 0)
  if file then
    local size = ffi.new("abnormal_winsize")
    local request = vim.uv.os_uname().sysname == "Darwin" and 0x40087468 or 0x5413
    local found = ffi.C.ioctl(file, request, size) == 0 and size.xpixel > 0
    vim.uv.fs_close(file)
    if found then
      return size.xpixel / size.col, size.ypixel / size.row
    end
  end
  return 10, 20
end

-- Images ---------------------------------------------------------------------

M.max_cells = #marks

-- The cells show an image by its number, which is their text colour. Neovims in two panes of one terminal
-- must not use the same numbers.
local first_id = (vim.uv.os_getpid() % 0x7ffe + 1) * 0x200
local frame, current = 0, nil

local function delete(id)
  send(("\27_Ga=d,d=I,q=2,i=%d\27\\"):format(id))
end

-- Fills the buffer with the cells of an image. draw() then says which image.
function M.fill(buf, columns, rows)
  local lines = {}
  for row = 1, rows do
    local cells = {}
    for column = 1, columns do
      cells[column] = placeholder .. marks[row] .. marks[column]
    end
    lines[row] = table.concat(cells)
  end
  vim.bo[buf].modifiable = true
  api.nvim_buf_set_lines(buf, 0, -1, false, lines)
  vim.bo[buf].modifiable = false
end

function M.draw(buf, png, columns, rows)
  local previous = current
  -- A new number every time makes Neovim draw the cells again, so an old image never stays on screen.
  frame = (frame + 1) % 16
  current = first_id + frame
  local data = vim.base64.encode(png)
  local header = ("a=T,U=1,f=100,t=d,q=2,i=%d,c=%d,r=%d,"):format(current, columns, rows)
  for from = 1, #data, 4096 do
    local more = from + 4096 <= #data and 1 or 0
    send(("\27_G%sm=%d;%s\27\\"):format(from == 1 and header or "", more, data:sub(from, from + 4095)))
  end
  local highlight = "AbImage" .. frame
  api.nvim_set_hl(0, highlight, { fg = current })
  api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
  for row = 0, rows - 1 do
    api.nvim_buf_set_extmark(buf, namespace, row, 0, { end_row = row + 1, end_col = 0, hl_group = highlight, strict = false })
  end
  -- Neovim does not draw by itself while it waits for a key.
  vim.cmd.redraw()
  if previous then
    -- Deleting it before the new one is on screen would leave a black panel.
    vim.defer_fn(function()
      delete(previous)
    end, 80)
  end
end

function M.clear(buf)
  api.nvim_buf_clear_namespace(buf, namespace, 0, -1)
  if current then
    delete(current)
    current = nil
  end
end

return M
