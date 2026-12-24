-- Browser panel for the wireframe. The page is real: agent-browser drives a headless
-- Chromium and Neovim shows it with the kitty graphics protocol.
-- An agent can use the same page: press y in the panel to copy the command.

local api = vim.api
local M = { session = "abnormal-demo", url = "", notes = {}, supported = nil }

local ns = api.nvim_create_namespace("abnormal_browser")
local hint_ns = api.nvim_create_namespace("abnormal_browser_hints")
local shot_path = vim.fn.tempname() .. ".png"
local state = { frame = 0, busy = false, tmux = false }
-- Named explicitly because some agents run shells without XDG_RUNTIME_DIR and would open another browser.
local socket_dir = vim.fs.joinpath(vim.fn.stdpath("run"), "abnormal")
M.command = ("AGENT_BROWSER_SOCKET_DIR=%s agent-browser --session %s"):format(vim.fn.shellescape(socket_dir), M.session)

-- Row and column marks from the kitty graphics protocol documentation.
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
local placeholder = vim.fn.nr2char(0x10EEEE)

-- Terminal -------------------------------------------------------------------

local function send(sequence)
  if state.tmux then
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
        vim.schedule(function() finish(true) end)
      end
    end,
  })
  send(query)
  vim.defer_fn(function() finish(false) end, timeout)
end

-- Asks the attached terminal instead of reading $TMUX, because a running Neovim can be
-- attached again from another terminal. No answer means it cannot draw images.
function M.detect(done)
  state.tmux = false
  ask_terminal("\27[>q", ">|tmux", 300, function(tmux)
    state.tmux = tmux
    ask_terminal("\27_Gi=4242,s=1,v=1,a=q,t=d,f=24;AAAA\27\\", "_Gi=4242;OK", 1200, function(supported)
      M.supported = supported
      done(supported)
    end)
  end)
end

local ffi = require("ffi")
ffi.cdef("typedef struct { unsigned short row, col, xpixel, ypixel; } aw_winsize; int ioctl(int, unsigned long, ...);")

-- Reads the size from the terminal of the attached client, because a Neovim server has no terminal.
local function cell_size()
  local ui = api.nvim_list_uis()[1]
  local pid = ui and vim.tbl_get(api.nvim_get_chan_info(ui.chan), "client", "attributes", "pid")
  if pid then
    local tty = vim.trim(vim.system({ "ps", "-o", "tty=", "-p", tostring(pid) }, { text = true }):wait().stdout)
    local file = vim.uv.fs_open("/dev/" .. tty, "r", 0)
    if file then
      local size = ffi.new("aw_winsize")
      local request = vim.uv.os_uname().sysname == "Darwin" and 0x40087468 or 0x5413
      local found = ffi.C.ioctl(file, request, size) == 0 and size.xpixel > 0
      vim.uv.fs_close(file)
      if found then
        return size.xpixel / size.col, size.ypixel / size.row
      end
    end
  end
  return 10, 20
end

-- Page -----------------------------------------------------------------------

local function browser(arguments, done)
  local command = vim.list_extend({ "agent-browser", "--session", M.session, "--json" }, arguments)
  vim.system(command, { text = true, env = { AGENT_BROWSER_SOCKET_DIR = socket_dir } }, vim.schedule_wrap(function(result)
    local ok, reply = pcall(vim.json.decode, result.stdout)
    if not ok or not reply.success then
      vim.notify("Browser: " .. tostring(ok and reply.error or result.stderr), vim.log.levels.WARN)
      state.busy = false
      return
    end
    if done then
      done(reply.data)
    end
  end))
end

local function draw(png)
  local previous = state.image
  -- A new id every time makes Neovim repaint the cells, so an old frame never stays on screen.
  state.frame = (state.frame + 1) % 16
  state.image = 0x2A0001 + state.frame
  local data = vim.base64.encode(png)
  local first = ("a=T,U=1,f=100,t=d,q=2,i=%d,c=%d,r=%d,"):format(state.image, state.columns, state.rows)
  for from = 1, #data, 4096 do
    local more = from + 4096 <= #data and 1 or 0
    send(("\27_G%sm=%d;%s\27\\"):format(from == 1 and first or "", more, data:sub(from, from + 4095)))
  end
  api.nvim_set_hl(0, "AwImage" .. state.image, { fg = state.image })
  api.nvim_buf_clear_namespace(M.buf, ns, 0, -1)
  for row = 0, state.rows - 1 do
    api.nvim_buf_set_extmark(M.buf, ns, row, 0, { end_row = row + 1, end_col = 0, hl_group = "AwImage" .. state.image, strict = false })
  end
  -- While Neovim waits for a key it does not repaint, and the cells would keep pointing at the deleted image.
  vim.cmd.redraw()
  if previous then
    vim.defer_fn(function() send(("\27_Ga=d,d=I,q=2,i=%d\27\\"):format(previous)) end, 80)
  end
end

local function window()
  return vim.iter(api.nvim_tabpage_list_wins(0)):find(function(win) return api.nvim_win_get_buf(win) == M.buf end)
end

-- Clicking, going back, or an agent can all lead to another page.
local function update_url()
  browser({ "get", "url" }, function(data)
    if data.url ~= M.url then
      local same_page = data.url:gsub("#.*", "") == M.url:gsub("#.*", "")
      M.url = data.url
      M.notes = same_page and M.notes or {}
      M.on_change()
    end
  end)
end

-- force: draw even when the page looks the same.
function M.refresh(force)
  if not M.supported or state.busy or not window() or M.url == "" then
    return
  end
  state.busy = true
  browser({ "screenshot", shot_path }, function()
    state.busy = false
    local png = vim.fn.readblob(shot_path)
    if window() and (force or png ~= state.png) then
      state.png = png
      draw(png)
      update_url()
    end
  end)
end

-- Matches the page to the panel, one image cell per screen cell.
-- again: start over, for example after attaching from another terminal.
function M.fit(again)
  local win = window()
  if not M.supported or not win then
    return
  end
  local columns = math.min(api.nvim_win_get_width(win), #marks)
  local rows = math.min(api.nvim_win_get_height(win) - 1, #marks)
  if not again and state.columns == columns and state.rows == rows then
    return M.refresh(true)
  end
  state.columns, state.rows = columns, rows
  local lines = {}
  for row = 1, rows do
    local cells = {}
    for column = 1, columns do
      cells[column] = placeholder .. marks[row] .. marks[column]
    end
    lines[row] = table.concat(cells)
  end
  vim.bo[M.buf].modifiable = true
  api.nvim_buf_set_lines(M.buf, 0, -1, false, lines)
  vim.bo[M.buf].modifiable = false
  local cell_width, cell_height = cell_size()
  local scale = math.max(1, math.floor(cell_width / 9 + 0.5))
  state.cell = { cell_width / scale, cell_height / scale }
  local width, height = math.floor(columns * state.cell[1]), math.floor(rows * state.cell[2])
  browser({ "set", "viewport", tostring(width), tostring(height), tostring(scale) }, function() M.refresh(true) end)
end

function M.open(url)
  browser({ "open", url }, function(data)
    M.url, M.notes = data.url or url, {}
    state.columns = nil
    M.fit()
    M.on_change()
  end)
end

function M.run(...)
  browser({ ... }, function() M.refresh(true) end)
end

-- Notes ----------------------------------------------------------------------

-- Runs in the page. Describes what is under the box and outlines it.
local mark_script = [[(() => {
  const [box, number, exact] = %s;
  const element = document.elementFromPoint(box.x + box.width / 2, box.y + box.height / 2) || document.body;
  const testId = element.dataset.testid;
  const selector = testId ? '[data-testid="' + testId + '"]' : element.id ? "#" + element.id
    : element.getAttribute("name") ? element.localName + '[name="' + element.getAttribute("name") + '"]' : "";
  const outline = document.createElement("div");
  outline.dataset.abnormalNote = number;
  outline.style.cssText = "position:absolute;z-index:2147483647;pointer-events:none;box-sizing:border-box;border:3px solid #e8590c;border-radius:4px;"
    + "left:" + (box.x + scrollX - 4) + "px;top:" + (box.y + scrollY - 4) + "px;width:" + (box.width + 8) + "px;height:" + (box.height + 8) + "px";
  const label = document.createElement("b");
  label.textContent = number;
  label.style.cssText = "position:absolute;left:-3px;top:-25px;min-width:24px;padding:0 6px;font:700 15px/24px sans-serif;text-align:center;color:#fff;background:#e8590c;border-radius:4px";
  outline.append(label);
  document.documentElement.append(outline);
  return exact ? selector : Math.round(box.width) + "x" + Math.round(box.height) + " around " + (selector || element.localName);
})()]]

local function page_name()
  local path = M.url:match("^file://(.*)")
  return path and vim.fn.fnamemodify(path, ":~:.") or M.url
end

local function add_note(box, name, exact)
  vim.ui.input({ prompt = name .. ": " }, function(comment)
    if not comment or comment == "" then
      return
    end
    local number = #M.notes + 1
    browser({ "eval", mark_script:format(vim.json.encode({ box, number, exact })) }, function(data)
      M.notes[number] = { name = name, target = data.result, comment = comment }
      M.refresh()
      if number == 1 then
        M.on_note("Page " .. page_name())
      end
      M.on_note(("[%d] %s: %s"):format(number, vim.trim(name .. " " .. data.result), comment))
    end)
  end)
end

function M.clear_notes()
  M.notes = {}
  M.run("eval", "document.querySelectorAll('[data-abnormal-note]').forEach((note) => note.remove())")
  M.on_change()
end

local hint_keys = "asdfghjklqwertyuiopzxcvbnm"

-- Puts a letter on every element in view and calls done with the one that was picked.
local function pick_element(done)
  state.busy = true
  browser({ "screenshot", "--annotate", shot_path .. ".hints.png" }, function(data)
    state.busy = false
    local targets = {}
    for _, item in ipairs(data.annotations or {}) do
      local row, column = math.floor(item.box.y / state.cell[2]), math.floor(item.box.x / state.cell[1])
      local key = hint_keys:sub(vim.tbl_count(targets) + 1, vim.tbl_count(targets) + 1)
      if key ~= "" and row >= 0 and row < state.rows and column >= 0 and column < state.columns then
        targets[key] = item
        api.nvim_buf_set_extmark(M.buf, hint_ns, row, 0, { virt_text = { { " " .. key .. " ", "AwKey" } }, virt_text_win_col = column })
      end
    end
    vim.cmd.redraw()
    local ok, key = pcall(vim.fn.getcharstr)
    api.nvim_buf_clear_namespace(M.buf, hint_ns, 0, -1)
    vim.cmd.redraw()
    if ok and targets[key] then
      done(targets[key])
    end
  end)
end

function M.annotate()
  pick_element(function(item) add_note(item.box, item.role .. ' "' .. item.name .. '"', true) end)
end

-- Uses a blockwise visual selection as the area.
function M.annotate_area()
  local from, to = vim.fn.getpos("v"), vim.fn.getpos(".")
  local left, right = vim.fn.virtcol("v"), vim.fn.virtcol(".")
  vim.cmd("normal! \27")
  local top, bottom = math.min(from[2], to[2]), math.max(from[2], to[2])
  left, right = math.min(left, right), math.max(left, right)
  local width, height = state.cell[1], state.cell[2]
  add_note({ x = (left - 1) * width, y = (top - 1) * height, width = (right - left + 1) * width, height = (bottom - top + 1) * height }, "Area", false)
end

function M.act()
  pick_element(function(item)
    if item.role ~= "textbox" then
      return M.run("click", "@" .. item.ref)
    end
    vim.ui.input({ prompt = "Type into " .. item.name .. ": " }, function(value)
      if value then
        M.run("fill", "@" .. item.ref, value)
      end
    end)
  end)
end

function M.close()
  if M.url ~= "" then
    -- Timers still run while this waits, and a new screenshot would start the browser again.
    M.url = ""
    vim.system({ "agent-browser", "--session", M.session, "close" }, { env = { AGENT_BROWSER_SOCKET_DIR = socket_dir } }):wait(3000)
  end
end

return M
