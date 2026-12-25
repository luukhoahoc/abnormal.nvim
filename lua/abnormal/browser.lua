-- The browser panel. agent-browser drives a hidden Chromium, and the panel shows what Chromium draws.
-- Agents can use the same page with the command from M.command().
local graphics = require("abnormal.graphics")
local screencast = require("abnormal.screencast")
local windows = require("abnormal.windows")

local api = vim.api
-- url is the page on screen, or "" before the first one. on_change is called when the bar above the panel is out of date.
local M = { url = "", loading = false, on_change = function() end }

local follow_delay = 500
-- A page that has not changed for this long gets a sharp picture on screens with many pixels.
local still_delay = 200
local hint_namespace = api.nvim_create_namespace("abnormal_browser_hints")
local area_namespace = api.nvim_create_namespace("abnormal_browser_area")
local hint_keys = "asdfghjklqwertyuiopzxcvbnm"
local typed_roles = { textbox = true, searchbox = true, combobox = true, spinbutton = true }

local session = "abnormal-" .. vim.uv.os_getpid()
-- Some agents run their shell without XDG_RUNTIME_DIR, and would open a second browser without this.
local socket_folder = vim.fs.joinpath(vim.fn.stdpath("run"), "abnormal")

local buffer
local screenshot = vim.fn.tempname() .. ".png"
-- nil until the terminal has answered.
local can_show_images
-- Size of the image in cells, and of one cell in CSS pixels. nil while the panel shows text.
local grid
-- The last one from Chromium, and the one on screen. Both are PNG in base64.
local live_picture, shown_picture
-- The connection to Chromium, and the page it belongs to.
local cast, cast_page
local follow_timer, still_timer
local following = false
-- The browser was started again, for example after a crash, and shows an empty page instead of M.url.
local page_lost = false
-- Commands that have not ended yet, by process number.
local running = {}
-- Neovim is about to exit.
local closing = false

function M.command()
  return ("AGENT_BROWSER_SOCKET_DIR=%s agent-browser --session %s"):format(vim.fn.shellescape(socket_folder), session)
end

local function report(problem)
  vim.notify("Browser: " .. problem, vim.log.levels.WARN)
end

-- Calls done(data), or failed(message).
local function run(arguments, done, failed)
  if closing then
    return
  end
  if vim.fn.executable("agent-browser") == 0 then
    (failed or report)("agent-browser is not installed any more")
    return
  end
  local process
  local command = vim.list_extend({ "agent-browser", "--session", session, "--json" }, arguments)
  process = vim.system(command, { text = true, env = { AGENT_BROWSER_SOCKET_DIR = socket_folder } }, vim.schedule_wrap(function(result)
    running[process.pid] = nil
    if closing then
      return
    end
    local ok, reply = pcall(vim.json.decode, result.stdout, { luanil = { object = true } })
    if ok and reply.success then
      done(reply.data or {})
    else
      (failed or report)(ok and reply.error or vim.trim(result.stderr .. result.stdout))
    end
  end))
  running[process.pid] = process
end

local function window()
  return windows.is_visible() and windows.find("browser") or nil
end

local function show_text(lines)
  graphics.clear(buffer)
  grid = nil
  vim.bo[buffer].modifiable = true
  api.nvim_buf_set_lines(buffer, 0, -1, false, vim.list_extend({ "" }, vim.tbl_map(function(line)
    return "  " .. line
  end, lines)))
  vim.bo[buffer].modifiable = false
  for line = 1, #lines do
    api.nvim_buf_set_extmark(buffer, hint_namespace, line, 0, { end_row = line + 1, end_col = 0, hl_group = line == 1 and "AbStrong" or "AbDim", strict = false })
  end
end

local function disconnect()
  if cast then
    cast:close()
    cast, cast_page = nil, nil
  end
end

local function stop_following()
  disconnect()
  if follow_timer then
    follow_timer:close()
    follow_timer = nil
  end
end

-- Draws the page again, for example because the terminal has lost the image.
function M.redraw()
  if shown_picture and grid and can_show_images and window() then
    graphics.draw(buffer, shown_picture, grid.columns, grid.rows)
  end
end

-- Live pictures have one pixel for each CSS pixel, however many the screen has. A screenshot has them all.
local function sharpen()
  local picture = live_picture
  run({ "screenshot", screenshot }, function()
    if picture == live_picture then
      shown_picture = vim.base64.encode(vim.fn.readblob(screenshot))
      M.redraw()
    end
  end, function() end)
end

local function receive(picture)
  -- Taking a screenshot makes Chromium send the same picture once more.
  if picture == live_picture then
    return
  end
  live_picture, shown_picture = picture, picture
  M.redraw()
  if grid and grid.scale > 1 then
    still_timer = still_timer or vim.uv.new_timer()
    still_timer:start(still_delay, 0, vim.schedule_wrap(sharpen))
  end
end

local function connect(page, done)
  run({ "get", "cdp-url" }, function(data)
    disconnect()
    if window() then
      local address = data.cdpUrl:gsub("/devtools/browser/.*", "/devtools/page/" .. page)
      local connection
      connection = screencast.start(address, receive, function()
        if cast == connection then
          cast, cast_page = nil, nil
        end
      end)
      cast, cast_page = connection, page
    end
    done()
  end, function(problem)
    stop_following()
    report(problem .. ". Press r to load the page again")
    done()
  end)
end

-- Shows the page that agent-browser uses now. A link, or an agent, can lead to another page or to a new tab.
local function follow(done)
  run({ "tab", "list" }, function(data)
    local tab = vim.iter(data.tabs):find(function(tab)
      return tab.active
    end)
    -- Chromium shows its own page when it cannot reach the address. The address is more useful.
    local is_current = M.url ~= "" and not M.loading
    if is_current and tab and tab.url == "about:blank" and M.url ~= tab.url then
      page_lost = true
      stop_following()
      live_picture, shown_picture = nil, nil
      M.show()
    elseif is_current and tab and tab.url ~= M.url and not vim.startswith(tab.url, "chrome-error:") then
      M.url = tab.url
      M.on_change()
    end
    if tab and not page_lost and (not cast or cast_page ~= tab.targetId) then
      connect(tab.targetId, done)
    else
      done()
    end
  end, function(problem)
    stop_following()
    -- The browser may have been closed on purpose.
    if M.url ~= "" then
      report(problem .. ". Press r to load the page again")
    end
    done()
  end)
end

-- tmux says nothing when its terminal is closed and it is attached again from a new one, which has no images.
local tmux_clients
local function watch_tmux()
  if not vim.env.TMUX_PANE or vim.fn.executable("tmux") == 0 then
    return
  end
  local command = { "tmux", "list-clients", "-t", vim.env.TMUX_PANE, "-F", "#{client_tty} #{client_created}" }
  vim.system(command, { text = true }, vim.schedule_wrap(function(result)
    local clients = result.stdout
    if result.code ~= 0 or clients == tmux_clients then
      return
    end
    local is_first = tmux_clients == nil
    tmux_clients = clients
    if clients == "" then
      M.terminal_gone()
    elseif not is_first then
      M.terminal_changed()
    end
  end))
end

local function follow_once()
  if not window() then
    disconnect()
    return
  end
  watch_tmux()
  if grid and can_show_images and not following then
    following = true
    follow(function()
      following = false
    end)
  end
end

local function start_following()
  if not follow_timer then
    follow_timer = vim.uv.new_timer()
    follow_timer:start(0, follow_delay, vim.schedule_wrap(follow_once))
  end
end

-- Gives the page the size of the panel, one image cell per screen cell. Calls done() when the page has it.
local function fit(done)
  local win = window()
  local columns = math.min(api.nvim_win_get_width(win), graphics.max_cells)
  -- The bar takes one line.
  local rows = math.min(api.nvim_win_get_height(win) - 1, graphics.max_cells)
  if rows < 1 or grid and grid.columns == columns and grid.rows == rows then
    done()
    return
  end
  local width, height = graphics.cell_size()
  -- Screens with many pixels get a page of normal size with more detail.
  local scale = math.max(1, math.floor(width / 9 + 0.5))
  grid = { columns = columns, rows = rows, width = width / scale, height = height / scale, scale = scale }
  api.nvim_buf_clear_namespace(buffer, hint_namespace, 0, -1)
  graphics.fill(buffer, columns, rows)
  M.redraw()
  local viewport = { math.floor(columns * grid.width), math.floor(rows * grid.height), scale }
  run(vim.list_extend({ "set", "viewport" }, vim.tbl_map(tostring, viewport)), done, function(problem)
    report(problem)
    done()
  end)
end

-- Call when the panel has appeared or changed its size.
function M.show()
  if not window() then
    return
  elseif vim.fn.executable("agent-browser") == 0 then
    show_text({ "agent-browser is not installed.", "npm install -g agent-browser && agent-browser install", "Then press r." })
  elseif not vim.o.termguicolors then
    show_text({ "This panel needs all colours.", ":set termguicolors, then press r." })
  elseif can_show_images == nil then
    show_text({ "Checking the terminal..." })
    graphics.detect(function(supported)
      can_show_images = supported
      M.show()
    end)
  elseif not can_show_images then
    show_text({ "This terminal cannot show images.", "Use Ghostty or kitty.", "In tmux: set -g allow-passthrough on", "In herdr: kitty_graphics = true under [terminal]", "Then press r." })
  elseif page_lost then
    show_text({ "The browser has no page now. It may have stopped.", "Press r to load " .. M.url .. " again." })
  elseif M.url == "" then
    show_text({ "No page yet.", "Press o to open one, for example localhost:3000 or a file." })
  else
    fit(start_following)
  end
end

-- Another terminal may be attached now. It has none of the images and may have another cell size.
function M.terminal_changed()
  can_show_images = nil
  grid = nil
  M.show()
end

function M.terminal_gone()
  can_show_images = nil
  disconnect()
end

local function address_of(text, folder)
  if text:find("^%a[%w+.-]*://") or text:find("^about:") or text:find("^data:") then
    return text
  end
  local path = vim.fs.normalize(text)
  path = vim.startswith(path, "/") and path or vim.fs.joinpath(folder, path)
  if vim.uv.fs_stat(path) then
    return vim.uri_from_fname(path)
  elseif text:find("^:?%d+$") or text:find("^:?%d+/") then
    return "http://localhost:" .. text:gsub("^:", "")
  end
  local host = text:match("^[^/:]+") or text
  local is_local = host == "localhost" or vim.endswith(host, ".localhost") or host:find("^%d+%.%d+%.%d+%.%d+$")
  return (is_local and "http://" or "https://") .. text
end

local function set_loading(loading)
  M.loading = loading
  M.on_change()
end

local function load_page()
  run({ "open", M.url }, function(data)
    M.url = data.url or M.url
    set_loading(false)
    M.show()
  end, function(problem)
    set_loading(false)
    report(problem)
    -- Chromium has a page about addresses it cannot reach. For any other problem there is nothing to show.
    if vim.startswith(problem, "Navigation failed") then
      M.show()
    else
      M.url = ""
      show_text(vim.list_extend({ "The browser did not start." }, vim.split(problem, "\n")))
    end
  end)
end

-- text is an address, a port of this computer, or a file in the folder.
function M.open(text, folder)
  if can_show_images == false or vim.fn.executable("agent-browser") == 0 then
    M.show()
    return
  end
  M.url = address_of(text, folder)
  page_lost = false
  set_loading(true)
  if cast or not can_show_images or not window() then
    load_page()
    return
  end
  -- Opening ends when the page has loaded completely. With an empty page first, the panel shows it while it loads.
  run({ "open" }, function()
    if not window() then
      load_page()
      return
    end
    grid = nil
    fit(function()
      follow(load_page)
    end)
  end, load_page)
end

local function act(...)
  if grid then
    run({ ... }, start_following)
  end
end

function M.reload()
  if page_lost then
    M.open(M.url)
  elseif grid then
    act("reload")
  else
    can_show_images = nil
    M.show()
  end
end

function M.back()
  if not grid then
    return
  end
  local function fail(problem)
    set_loading(false)
    report(problem)
  end
  set_loading(true)
  run({ "back" }, function(data)
    if data.url ~= "about:blank" then
      set_loading(false)
      return
    end
    -- Chromium starts with an empty page, which is no use to anyone.
    run({ "forward" }, function()
      set_loading(false)
      vim.notify("This is the first page")
    end, fail)
  end, fail)
end

function M.forward()
  act("forward")
end

function M.scroll(direction)
  if grid then
    act("scroll", direction, tostring(math.floor(grid.rows * grid.height / 2)))
  end
end

function M.press_enter()
  act("press", "Enter")
end

-- One key each when there are enough of them, otherwise two.
local function labels(count)
  local result = {}
  for index = 0, count - 1 do
    local first, second = math.floor(index / #hint_keys) + 1, index % #hint_keys + 1
    result[index + 1] = (count > #hint_keys and hint_keys:sub(first, first) or "") .. hint_keys:sub(second, second)
  end
  return result
end

local function read_label(targets)
  local typed = ""
  while true do
    local ok, key = pcall(vim.fn.getcharstr)
    typed = typed .. (ok and key or "")
    if targets[typed] then
      return targets[typed]
    end
    local more = vim.iter(targets):any(function(label)
      return vim.startswith(label, typed)
    end)
    if not ok or not more then
      return nil
    end
  end
end

-- Puts keys on the elements in view and calls done(element) with the one that was picked.
-- element: ref, role, name and box = { x, y, width, height } in CSS pixels.
function M.pick_element(is_wanted, done)
  if not grid then
    return
  end
  run({ "screenshot", "--annotate", screenshot .. ".elements.png" }, function(data)
    if not grid or api.nvim_get_current_buf() ~= buffer then
      return
    end
    local elements = vim.tbl_filter(function(element)
      element.row, element.column = math.floor(element.box.y / grid.height), math.floor(element.box.x / grid.width)
      return is_wanted(element) and element.row >= 0 and element.row < grid.rows and element.column >= 0 and element.column < grid.columns
    end, data.annotations or {})
    elements = vim.list_slice(elements, 1, #hint_keys * #hint_keys)
    if #elements == 0 then
      vim.notify("Nothing to pick on this part of the page")
      return
    end
    local targets = {}
    for index, label in ipairs(labels(#elements)) do
      local element = elements[index]
      if element then
        targets[label] = element
        api.nvim_buf_set_extmark(buffer, hint_namespace, element.row, 0, { virt_text = { { " " .. label .. " ", "AbKey" } }, virt_text_win_col = element.column })
      end
    end
    vim.cmd.redraw()
    local picked = read_label(targets)
    api.nvim_buf_clear_namespace(buffer, hint_namespace, 0, -1)
    vim.cmd.redraw()
    if picked then
      done(picked)
    end
  end)
end

-- Clicks an element, or types into it.
function M.use_element()
  M.pick_element(function(element)
    return element.role ~= "heading"
  end, function(element)
    local ref = "@" .. element.ref
    if not typed_roles[element.role] then
      act("click", ref)
      return
    end
    vim.ui.input({ prompt = ("Type into %s: "):format(element.name or element.role) }, function(value)
      if not value then
        return
      end
      run({ "fill", ref, value }, start_following, function(problem)
        -- A list of choices has the same role as a field with suggestions.
        if element.role == "combobox" then
          act("select", ref, value)
        else
          report(problem)
        end
      end)
    end)
  end)
end

-- The selected cells: top, bottom, left and right, counted from 1. nil without a selection.
local function selected_cells()
  local mode = vim.fn.mode()
  if not grid or api.nvim_get_current_buf() ~= buffer or not vim.list_contains({ "v", "V", "\22" }, mode) then
    return nil
  end
  local first, last = vim.fn.line("v"), vim.fn.line(".")
  local from, to = vim.fn.virtcol("v"), vim.fn.virtcol(".")
  if mode == "V" then
    from, to = 1, grid.columns
  end
  return { top = math.min(first, last), bottom = math.max(first, last), left = math.min(from, to), right = math.max(from, to) }
end

-- The image covers the colour of a selection, so the selection gets a frame.
local function draw_selection()
  api.nvim_buf_clear_namespace(buffer, area_namespace, 0, -1)
  local cells = selected_cells()
  if not cells then
    return
  end
  local function put(row, column, text)
    api.nvim_buf_set_extmark(buffer, area_namespace, row - 1, 0, { virt_text = { { text, "AbKey" } }, virt_text_win_col = column - 1 })
  end
  local side = (" "):rep(cells.right - cells.left + 1)
  put(cells.top, cells.left, side)
  put(cells.bottom, cells.left, side)
  for row = cells.top + 1, cells.bottom - 1 do
    put(row, cells.left, " ")
    put(row, cells.right, " ")
  end
end

-- The part of the page under the selection, in CSS pixels, or nil without a selection. Ends Visual mode.
function M.selected_area()
  local cells = selected_cells()
  if not cells then
    return nil
  end
  vim.cmd("normal! \27")
  draw_selection()
  return {
    x = (cells.left - 1) * grid.width,
    y = (cells.top - 1) * grid.height,
    width = (cells.right - cells.left + 1) * grid.width,
    height = (cells.bottom - cells.top + 1) * grid.height,
  }
end

-- Runs JavaScript in the page.
function M.evaluate(script, done)
  run({ "eval", script }, function(data)
    done(data.result)
  end)
end

function M.capture(path, done)
  run({ "screenshot", path }, done)
end

function M.copy_command()
  vim.fn.setreg("+", M.command())
  vim.fn.setreg('"', M.command())
  vim.notify("Copied the command that uses this page")
end

function M.setup(buf, on_change)
  buffer, M.on_change = buf, on_change
  api.nvim_create_autocmd({ "CursorMoved", "ModeChanged" }, { buffer = buf, callback = draw_selection })
end

-- Only for the end of Neovim. Nothing can be opened afterwards.
function M.close()
  closing = true
  -- A command that is still on its way would start the browser again after it was closed.
  vim.wait(3000, function()
    return next(running) == nil
  end, 10)
  for _, process in pairs(running) do
    process:kill("sigkill")
  end
  if M.url ~= "" and vim.fn.executable("agent-browser") == 1 then
    -- A late screenshot would start the browser again.
    M.url = ""
    stop_following()
    graphics.clear(buffer)
    local closed = false
    vim.system({ "agent-browser", "--session", session, "close" }, { env = { AGENT_BROWSER_SOCKET_DIR = socket_folder } }, function()
      closed = true
    end)
    vim.wait(3000, function()
      return closed
    end, 10)
  end
end

return M
