-- What the user can do with sessions, worktrees and prompts. actions.lua maps the keys.
local agents = require("abnormal.agents")
local blocks = require("abnormal.blocks")
local browser = require("abnormal.browser")
local changes = require("abnormal.changes")
local history = require("abnormal.history")
local page_notes = require("abnormal.page_notes")
local palette = require("abnormal.palette")
local permissions = require("abnormal.permissions")
local prompt = require("abnormal.prompt")
local review = require("abnormal.review")
local sidebar = require("abnormal.sidebar")
local store = require("abnormal.store")
local terminal = require("abnormal.terminal")
local view = require("abnormal.view")
local windows = require("abnormal.windows")
local worktree = require("abnormal.worktree")

local api = vim.api
local M = {}

M.is_open = windows.is_visible

-- Commands that the workspace answers itself. They return false to leave the text to the agent.
local commands = {
  new = function(session)
    M.new_session({ cwd = session.cwd })
  end,
  model = function(session, name)
    if #agents.models(session) == 0 and session.state ~= "starting" then
      return false
    end
    M.choose_model(name)
  end,
  agent = function(_, name)
    M.choose_agent(name)
  end,
}

function M.send_prompt()
  local buf = api.nvim_get_current_buf()
  local session = view.current
  local text = vim.trim(table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n"))
  local name, argument = text:match("^/(%l+)%s*(.*)$")
  -- These go on in Insert mode, to type into the list or the new prompt. Neovim cannot leave it and start it again at once.
  if commands[name] and commands[name](session, argument) ~= false then
    api.nvim_buf_set_lines(buf, 0, -1, false, {})
    return
  end
  vim.cmd.stopinsert()
  if text ~= "" and agents.send(session, text) then
    -- Sending to a stopped agent gives the session a new prompt buffer.
    buf = agents.prompt_buffer(session)
    api.nvim_buf_set_lines(buf, 0, -1, false, {})
    view.follow(session)
    prompt.draw_hint(buf, session)
    if #page_notes.pictures_in(text) > 0 then
      -- The agent has them now, and they would be in the way when it looks at the page.
      page_notes.clear()
    end
  end
end

-- Closes the session here. The agent keeps its own history of the conversation.
local function close_session(session)
  local opened = store.opened()
  local index = vim.fn.index(vim.tbl_map(function(other)
    return other.id
  end, opened), session.id) + 1
  local neighbour = opened[index + 1] or opened[index - 1]
  store.remove_session(session)
  history.forget(session)
  view.drop_session(session, neighbour)
end

local function current_place()
  local session = view.current
  return session and { root = session.root, path = session.worktree } or {}
end

local function is_busy(session)
  return session.state == "working" or session.state == "waiting"
end

local function confirm(question)
  return vim.fn.confirm(question, "&Yes\n&No", 2) == 1
end

function M.close_session(session)
  if not is_busy(session) or confirm(("%s is still working. Stop and close it?"):format(session.title)) then
    close_session(session)
  end
end

local function add_worktree(place, branch, options)
  vim.notify("Creating a worktree for " .. branch)
  worktree.add(place.root, place.path, branch, options, function(path, failure)
    if path then
      M.new_session({ cwd = path })
    else
      vim.notify(failure, vim.log.levels.ERROR)
    end
  end)
end

-- Asks what a new branch starts from. The branch that is checked out in place comes first.
local function choose_start(place, name, branches)
  local current = { text = "What is checked out here", detail = "current" }
  local items = {}
  for _, branch in ipairs(branches) do
    if branch.path == place.path then
      current.text = branch.name
    else
      items[#items + 1] = {
        text = branch.remote and branch.remote .. "/" .. branch.name or branch.name,
        detail = branch.age,
        run = function()
          add_worktree(place, name, { start = branch.ref })
        end,
      }
    end
  end
  current.run = function()
    add_worktree(place, name, { start = "HEAD" })
  end
  table.insert(items, 1, current)
  palette.pick(("Start %s from"):format(name), items)
end

-- Starts a session on a branch, in the worktree that has it or in a new one.
-- place: root and path. Without it, the worktree of the open session.
function M.choose_branch(place)
  place = place or current_place()
  if not place.root then
    vim.notify("This folder is not a git repository, so it has no branches")
    return
  end
  worktree.branches(place.root, function(branches, failure)
    if failure then
      vim.notify(failure, vim.log.levels.ERROR)
      return
    end
    local names = {}
    local items = vim.tbl_map(function(branch)
      names[branch.name] = true
      local where = branch.path and "open in " .. vim.fs.basename(branch.path)
        or branch.remote and "from " .. branch.remote
        or ""
      return {
        text = branch.name,
        -- Only the name, or a new name could match the age of another branch.
        search = branch.name,
        detail = where .. "  " .. branch.age,
        run = function()
          if branch.path then
            M.new_session({ cwd = branch.path })
          else
            add_worktree(place, branch.name, { track = branch.remote and branch.ref })
          end
        end,
      }
    end, branches)
    palette.pick("Session on a branch, or type a new name", items, function(name)
      if names[name] then
        return
      end
      return {
        icon = "+",
        highlight = "AbGreen",
        text = name,
        detail = "new branch",
        run = function()
          choose_start(place, name, branches)
        end,
      }
    end)
  end)
end

local function has_unsaved_files(folder)
  for _, buf in ipairs(api.nvim_list_bufs()) do
    if vim.bo[buf].modified and vim.startswith(api.nvim_buf_get_name(buf), folder .. "/") then
      return true
    end
  end
  return false
end

function M.delete_worktree(place)
  if not place.root or place.path == place.root then
    vim.notify("This is the main folder of the project, so it stays")
    return
  end
  local inside = vim.tbl_filter(function(session)
    return session.worktree == place.path
  end, store.sessions)
  if vim.iter(inside):any(is_busy) then
    vim.notify("An agent is still working in this worktree. Stop it first")
    return
  elseif has_unsaved_files(place.path) then
    vim.notify("This worktree has files with unsaved changes in Neovim")
    return
  elseif not confirm(("Delete %s?\nIts branch stays. Files that git ignores, such as .env, are deleted too."):format(place.path)) then
    return
  end
  worktree.remove(place.root, place.path, function(failure)
    if failure then
      vim.notify("The worktree stays. " .. failure, vim.log.levels.WARN)
      return
    end
    terminal.close(place.path)
    for _, session in ipairs(inside) do
      close_session(session)
    end
    view.refresh_worktrees(place.root)
    vim.notify("Deleted " .. place.path)
  end)
end

function M.toggle_grouping()
  sidebar.by_project = not sidebar.by_project
  view.draw()
end

function M.write_prompt()
  if view.go_to("prompt") then
    vim.cmd("startinsert!")
  end
end

function M.answer(block, key)
  for _, choice in ipairs(block and blocks.choices(block.ask) or {}) do
    if choice.key == key then
      agents.answer(view.current, block, choice.option)
      return
    end
  end
end

function M.stop_agent()
  if view.current then
    agents.stop(view.current)
  end
end

-- options: cwd, agent, permission.
function M.new_session(options)
  view.open()
  local session = agents.start(options)
  if session then
    if session.root then
      view.refresh_worktrees(session.root)
    end
    view.open_session(session)
    M.write_prompt()
  end
end

function M.new_session_here()
  local session = view.current or {}
  M.new_session({ cwd = session.cwd, agent = session.agent })
end

-- Without the name of an installed agent, asks for one.
function M.choose_agent(name)
  local place = current_place()
  local function start(agent)
    if agent then
      M.new_session({ cwd = place.path, agent = agent })
    end
  end
  local available = agents.available()
  if vim.list_contains(available, name) then
    start(name)
  else
    vim.ui.select(available, { prompt = "Agent" }, start)
  end
end

-- query is what to search for at first.
function M.choose_model(query)
  local session = view.current
  if not session then
    return
  end
  local models, current = agents.models(session)
  if #models == 0 then
    local problem = session.state == "starting" and "%s is still starting" or "%s has no models to choose from"
    vim.notify(problem:format(session.agent))
    return
  end
  local items = {}
  for _, model in ipairs(models) do
    local is_current = model.value == current
    table.insert(items, is_current and 1 or #items + 1, {
      icon = is_current and "●" or nil,
      highlight = is_current and "AbGreen" or nil,
      text = model.name,
      detail = model.value,
      run = function()
        if not is_current and not agents.set_model(session, model.value) then
          vim.notify("Stop the agent first. It is still working with the old model")
        end
        M.write_prompt()
      end,
    })
  end
  palette.pick("Model of " .. session.agent, items, nil, query)
end

function M.next_permission()
  local session = view.current
  if not session then
    return
  end
  local permission = permissions.next(session.agent, session.permission)
  if not agents.set_permission(session, permission) then
    vim.notify("Stop the agent first. What it is doing now would go on with the old permissions")
  end
end

-- Goes to the newest session of a folder, or starts one. Without a folder the open session stays.
function M.open(folder)
  local cwd = vim.uv.fs_realpath(folder or vim.fn.getcwd())
  if not cwd then
    vim.notify("There is no folder " .. folder, vim.log.levels.ERROR)
    return
  end
  view.open()
  if view.current and (not folder or view.current.cwd == cwd) then
    return
  end
  local last = history.last_in(cwd)
  if last then
    M.show_session(last)
  else
    M.new_session({ cwd = cwd })
  end
end

function M.toggle()
  if windows.is_visible() then
    view.leave()
  else
    M.open()
  end
end

-- Leaves the terminal while Neovim and the agents go on.
function M.detach()
  if vim.g.abnormal_server then
    vim.cmd.detach()
  elseif vim.env.HERDR_ENV or vim.env.TMUX then
    vim.notify("Detach from " .. (vim.env.HERDR_ENV and "herdr" or "tmux") .. " instead. Neovim goes on there")
  else
    vim.notify("This Neovim ends with its terminal. Start it with bin/abnormal to keep it running")
  end
end

-- Goes to a session that waits for an answer, then to one that ended out of sight.
function M.next_session()
  local on_screen = windows.is_visible() and view.current
  local target
  for _, session in ipairs(store.sessions) do
    if session ~= on_screen and session.state == "waiting" then
      target = session
      break
    end
    target = target or session.unseen and session
  end
  if not target and on_screen and on_screen.state == "waiting" then
    target = on_screen
  end
  if not target then
    vim.notify("Nothing needs you")
    return
  end
  M.show_session(target)
end

-- Returns false when the session is from an earlier run and cannot be opened.
local function resume(session)
  if history.is_open_elsewhere(session) then
    vim.notify("This session is open in another Neovim")
    return false
  end
  local started = agents.resume(session)
  if started then
    history.save(session)
  end
  return started
end

function M.show_session(session)
  view.open()
  if session.acp_id and not session.manager and not resume(session) then
    return
  end
  view.open_session(session)
  view.go_to("chat")
end

function M.open_palette()
  history.restore()
  palette.open(M.show_session, view.go_to)
end

M.show_keys = palette.show_keys

-- Changes -------------------------------------------------------------------

-- Returns false when the session has no prompt, for example because its agent did not start.
local function add_to_prompt(session, text, previous)
  local buf = agents.prompt_buffer(session)
  if not buf then
    vim.notify(session.agent .. " is not running, so there is no prompt to add this to")
    return false
  end
  prompt.add(buf, session, text, previous)
  return true
end

local function describe_problems(buf, path)
  local lines = {}
  for _, problem in ipairs(vim.diagnostic.get(buf)) do
    local severity = vim.diagnostic.severity[problem.severity]:lower()
    lines[#lines + 1] = ("- `%s:%d` %s: %s"):format(path, problem.lnum + 1, severity, (problem.message:gsub("%s+", " ")))
  end
  return table.concat(lines, "\n")
end

-- Puts what the user looks at in a normal window into the prompt, and goes there to write about it.
-- what is "place" for the lines from first to last, "file" or "problems".
function M.add(what, first, last)
  local name = api.nvim_buf_get_name(0)
  if name == "" or vim.bo.buftype ~= "" then
    vim.notify("Go to a file first, to add it to the prompt")
    return
  end
  local buf, is_modified = api.nvim_get_current_buf(), vim.bo.modified
  if what == "problems" and #vim.diagnostic.get(buf) == 0 then
    vim.notify("This file has no problems")
    return
  end
  local describe = {
    file = function(path)
      return ("- `%s`: "):format(path)
    end,
    place = function(path)
      return ("- `%s:%s`: "):format(path, first == last and first or first .. "-" .. last)
    end,
    problems = function(path)
      return describe_problems(buf, path)
    end,
  }
  M.open()
  local session = view.current
  -- The agent reads paths from its own folder.
  if session and add_to_prompt(session, describe[what](vim.fs.relpath(session.cwd, name) or name)) then
    M.write_prompt()
    if is_modified then
      vim.notify("The agent reads the file from disk, and it has changes that are not saved")
    end
  end
end

function M.comment_on_changes()
  local session = view.current
  local first, last = vim.fn.line("v"), vim.fn.line(".")
  if vim.fn.mode():lower() == "v" then
    vim.cmd("normal! \27")
  end
  if first > last then
    first, last = last, first
  end
  -- The agent reads paths from its own folder, which may be below the worktree.
  local folder = session and session.cwd ~= session.worktree and session.worktree .. "/" or ""
  local label, description = changes.describe(first, last, folder)
  if not session or not label then
    vim.notify("Put the cursor on a changed file, or select lines of one file")
    return
  end
  vim.ui.input({ prompt = ("Comment on %s: "):format(label) }, function(comment)
    comment = vim.trim(comment or "")
    if comment ~= "" then
      add_to_prompt(session, ("- %s: %s"):format(description, comment))
    end
  end)
end

function M.open_changed_file()
  local place = changes.place_under_cursor()
  if place and view.current then
    view.open_file(vim.fs.joinpath(view.current.worktree, place.path), place.number)
  end
end

function M.review()
  local session = view.current
  if not session then
    return
  end
  -- The review belongs to the folder of the window it starts from.
  view.go_to("chat")
  local exported
  review.open(session, {
    on_comments = function(text)
      if session.cwd ~= session.worktree then
        text = ("Paths below are relative to %s.\n"):format(session.worktree) .. text
      end
      if add_to_prompt(session, text, exported) then
        exported = text
      end
    end,
    on_close = function()
      if not session.closed then
        M.show_session(session)
        view.go_to("prompt")
      end
    end,
  })
end

function M.open_page()
  local folder = view.current and view.current.worktree or vim.fn.getcwd()
  vim.ui.input({ prompt = "Open: ", default = browser.url, completion = "file" }, function(address)
    address = vim.trim(address or "")
    if address ~= "" then
      browser.open(address, folder)
    end
  end)
end

local function add_page_note(box, name)
  local session = view.current
  if not session or not agents.prompt_buffer(session) then
    vim.notify("There is no session to write the note for")
    return
  end
  vim.ui.input({ prompt = ("Note on %s: "):format(name) }, function(comment)
    comment = vim.trim(comment or "")
    if comment == "" then
      return
    end
    page_notes.add(box, name, comment, function(note, heading, picture)
      local buf = agents.prompt_buffer(session)
      local written = buf and table.concat(api.nvim_buf_get_lines(buf, 0, -1, false), "\n") or ""
      local has_picture = written:find(picture, 1, true) ~= nil
      add_to_prompt(session, has_picture and note or heading .. "\n" .. note)
    end)
  end)
end

function M.annotate()
  browser.pick_element(function()
    return true
  end, function(element)
    add_page_note(element.box, ('%s "%s"'):format(element.role, element.name or ""))
  end)
end

function M.annotate_area()
  local area = browser.selected_area()
  if area then
    add_page_note(area, ("area of %dx%d pixels"):format(area.width, area.height))
  else
    vim.notify("Select an area of the page with Ctrl-v first")
  end
end

-- Sidebar. Headings stand for the open session.

local function place_under_cursor()
  return view.item_under_cursor() or current_place()
end

function M.open_under_cursor()
  local item = view.item_under_cursor()
  if item and item.session then
    M.show_session(item.session)
  elseif item then
    M.new_session({ cwd = item.path })
  end
end

function M.new_session_under_cursor()
  M.new_session({ cwd = place_under_cursor().path })
end

function M.choose_branch_under_cursor()
  M.choose_branch(place_under_cursor())
end

function M.close_under_cursor()
  local item = view.item_under_cursor()
  if item and item.session then
    M.close_session(item.session)
  end
end

function M.delete_worktree_under_cursor()
  M.delete_worktree(place_under_cursor())
end

return M
