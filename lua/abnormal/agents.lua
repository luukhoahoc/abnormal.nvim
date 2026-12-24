-- The only file that talks to agentic.nvim. Events go into the store, answers go back to the agent.
--
-- agentic.nvim's public hooks leave out tool calls and stay silent while an old session is replayed.
-- SessionManager:_build_handlers sees every event, so that function is wrapped. It is private,
-- which is why lazy.lua pins the version.
local config = require("abnormal.config")
local edits = require("abnormal.edits")
local store = require("abnormal.store")

local M = {}

local required = {
  ["agentic"] = { "setup" },
  ["agentic.session_registry"] = { "create", "destroy" },
  ["agentic.session_manager"] = { "_build_handlers", "_handle_input_submit", "on_session_ready", "stop_generation" },
  ["agentic.ui.permission_manager"] = { "resolve" },
  ["agentic.ui.window_decoration"] = { "render_header" },
  ["agentic.acp.acp_client"] = { "_set_state", "is_connected", "load_session", "reconnect", "send_prompt", "stop_generation" },
}

local max_title_requests = 3

-- The session being created. agentic.nvim asks for its handlers before create() returns.
local creating

local function missing_functions()
  local missing = {}
  for name, functions in pairs(required) do
    local ok, module = pcall(require, name)
    for _, key in ipairs(functions) do
      if not ok or type(module[key]) ~= "function" then
        missing[#missing + 1] = name .. "." .. key
      end
    end
  end
  table.sort(missing)
  return missing
end

-- omp writes "$ command" and "read: path". The chat already shows what kind of tool it is.
local function clean_title(call)
  if call.kind == "execute" then
    return (call.argument:gsub("^%$ ", ""))
  end
  return (call.argument:gsub("^%l+: ", ""))
end

local function on_tool(session, call)
  local previous = store.find_tool(session, call.tool_call_id)
  local fields = { tool = call.kind, status = call.status, path = call.file_path }
  if call.argument then
    local title = clean_title(call)
    -- omp shortens the title when it asks for permission. Keep the full one.
    if not (previous and previous.title and vim.startswith(previous.title, title)) then
      fields.title = title
    end
  end
  if call.body then
    fields[call.status == "pending" and "input" or "output"] = call.body
  end
  if (call.kind or previous and previous.tool) == "edit" then
    fields.edits = edits.from_call(call, session.cwd)
    fields.path = fields.path or fields.edits and fields.edits[1].path
  end
  store.tool(session, call.tool_call_id, fields)
end

local function one_line(text)
  return vim.trim((text:gsub("%s+", " ")))
end

local text_kinds = { agent_message_chunk = "text", agent_thought_chunk = "thought" }

local function on_update(session, update, replaying)
  local kind = text_kinds[update.sessionUpdate]
  if update.sessionUpdate == "user_message_chunk" and replaying then
    kind = "user"
  end
  if kind and update.content and update.content.text then
    store.append(session, kind, update.content.text)
  elseif update.sessionUpdate == "usage_update" then
    store.set(session, { usage = { used = update.used, size = update.size } })
  elseif update.sessionUpdate == "session_info_update" and type(update.title) == "string" and update.title ~= "" then
    store.set(session, { title = one_line(update.title), named = true })
  end
end

local function observe(session, handlers, is_replaying)
  local observers = {
    on_session_update = function(update)
      on_update(session, update, is_replaying ~= nil and is_replaying())
    end,
    on_tool_call = function(call)
      on_tool(session, call)
    end,
    on_tool_call_update = function(call)
      on_tool(session, call)
    end,
    on_request_permission = function(request)
      store.ask(session, request.toolCall.toolCallId, request.options)
    end,
  }
  for name, observer in pairs(observers) do
    local original = handlers[name]
    handlers[name] = function(event, ...)
      -- The reply to a title request is not part of the conversation.
      if session.asking_title and event.sessionUpdate == "agent_message_chunk" then
        return
      end
      original(event, ...)
      -- A reopened session replays a conversation that the chat already shows.
      if not (session.reopening and is_replaying and is_replaying()) then
        observer(event, ...)
      end
    end
  end
  return handlers
end

-- Some agents send a title over ACP only after a command. omp is one of them.
local function ask_for_title(session)
  local command = config.options.agents[session.agent].title_command
  local requests = session.title_requests or 0
  if not command or session.named or requests >= max_title_requests then
    return
  end
  session.title_requests = requests + 1
  session.asking_title = true
  local manager = session.manager
  manager.agent:send_prompt(manager.session_id, { { type = "text", text = command } }, function()
    -- agentic.nvim delivers messages one tick later than results, so the last words are still on their way.
    vim.schedule(function()
      session.asking_title = false
    end)
  end)
end

local function on_response_complete(data)
  for _, session in ipairs(store.sessions) do
    local manager = session.manager
    -- Another prompt may have been sent during this turn, and its answer is still coming.
    if manager and manager.session_key == data.session_key and not manager.is_generating and not session.lost then
      local problem = data.error and (data.error.message or vim.inspect(data.error))
      store.finish_turn(session, not data.success and (problem or "The agent stopped with an error") or nil)
      if data.success then
        ask_for_title(session)
      end
    end
  end
end

-- One process serves every session of an agent, so all of them stop together.
local function on_agent_lost(client)
  if vim.v.exiting ~= vim.NIL then
    return
  end
  for _, session in ipairs(store.sessions) do
    if session.manager and session.manager.agent == client and session.state ~= "starting" and not session.lost then
      session.lost = true
      session.asking_title = false
      vim.schedule(function()
        store.finish_turn(session, session.agent .. " stopped running. Your next message starts it again and continues this session.")
      end)
    end
  end
end

local function provider_name(agent, permission)
  return "abnormal-" .. agent .. "-" .. permission
end

-- The integrations that herdr installs in agents would report over the state of the whole workspace.
local function agent_environment(agent)
  return vim.tbl_extend("force", vim.env.HERDR_PANE_ID and { HERDR_PANE_ID = "" } or {}, agent.env or {})
end

local function providers()
  local result = {}
  for name, agent in pairs(config.options.agents) do
    for _, permission in ipairs({ "agent", "ask" }) do
      local args = permission == "ask" and agent.ask_args or agent.args
      result[provider_name(name, permission)] = { name = name, command = agent.command, args = args, env = agent_environment(agent) }
    end
  end
  return result
end

local ready = false

-- Returns false after telling the user what is wrong.
function M.setup()
  if ready then
    return true
  end
  local missing = missing_functions()
  if #missing > 0 then
    vim.notify(
      "abnormal.nvim cannot use this version of agentic.nvim. Install the one pinned in lazy.lua.\nMissing: "
        .. table.concat(missing, ", "),
      vim.log.levels.ERROR
    )
    return false
  end

  local options = vim.deepcopy(config.options.agentic)
  local user_hook = vim.tbl_get(options, "hooks", "on_response_complete")
  require("agentic").setup(vim.tbl_deep_extend("force", options, {
    acp_providers = providers(),
    diff_preview = { enabled = false },
    hooks = {
      on_response_complete = function(data)
        on_response_complete(data)
        if user_hook then
          user_hook(data)
        end
      end,
    },
  }))

  local manager = require("agentic.session_manager")
  local build_handlers = manager._build_handlers
  function manager:_build_handlers(is_replaying)
    local handlers = build_handlers(self, is_replaying)
    return creating and observe(creating, handlers, is_replaying) or handlers
  end

  -- The workspace draws its own bars. Two writers on one bar would take turns and flicker.
  require("agentic.ui.window_decoration").render_header = function() end

  local client = require("agentic.acp.acp_client")
  local set_state = client._set_state
  function client:_set_state(state)
    set_state(self, state)
    if state == "disconnected" or state == "error" then
      on_agent_lost(self)
    end
  end

  -- agentic.nvim passes the current folder, but a session reopens only in its own.
  local load_session = client.load_session
  function client:load_session(id, cwd, ...)
    for _, session in ipairs(store.sessions) do
      if session.acp_id == id then
        cwd = session.cwd
      end
    end
    return load_session(self, id, cwd, ...)
  end
  ready = true
  return true
end

-- root is the folder of the main worktree, or the repository itself when it is bare. It is nil outside git.
local function git_place(cwd)
  local command = { "git", "-C", cwd, "rev-parse", "--path-format=absolute", "--git-common-dir", "--show-toplevel", "--abbrev-ref", "HEAD" }
  local result = vim.system(command, { text = true }):wait()
  local common, worktree, branch = (result.stdout or ""):match("^(.-)\n(.-)\n(.-)\n")
  if result.code ~= 0 or not common then
    return { project = vim.fs.basename(cwd), worktree = cwd }
  end
  local parent = vim.fs.dirname(common)
  local is_bare = vim.fs.basename(common) ~= ".git"
  return { project = vim.fs.basename(parent), root = is_bare and common or parent, worktree = worktree, branch = branch }
end

-- Creates the agentic.nvim session. spec says whether it is new or loaded from the agent's history.
local function open(session, spec, on_failure)
  creating = session
  local ok, manager = pcall(require("agentic.session_registry").create, provider_name(session.agent, session.permission), spec)
  creating = nil
  if not ok or not manager then
    store.finish_turn(session, ("Could not start %s. Check that it is installed and runs in a terminal."):format(session.agent))
    return
  end

  session.manager = manager
  manager:on_session_ready(function()
    session.acp_id = manager.session_id
    session.reopening = false
    store.set(session, { state = "idle" })
    local queue = session.queue
    session.queue = {}
    for _, text in ipairs(queue) do
      M.send(session, text)
    end
  end, function()
    session.manager = nil
    on_failure()
  end)
end

local function open_new(session)
  local spec = {
    kind = "new",
    cwd = function()
      return session.cwd
    end,
  }
  open(session, spec, function()
    store.finish_turn(session, ("%s did not open a session. Run it once in a terminal to check its login."):format(session.agent))
  end)
end

-- Starts a stopped agent again and loads the same conversation.
local function reopen(session)
  local old = session.manager
  local draft = vim.api.nvim_buf_get_lines(M.prompt_buffer(session), 0, -1, false)
  if not old.agent:is_connected() then
    old.agent:reconnect()
  end
  session.lost = false
  session.reopening = true
  session.state = "starting"
  open(session, { kind = "load", session_id = session.acp_id, title = session.title }, function()
    session.reopening = false
    store.add_text(session, "error", session.agent .. " could not reopen this conversation, so it starts without the messages above.")
    session.state = "starting"
    open_new(session)
  end)
  if session.manager then
    vim.api.nvim_buf_set_lines(M.prompt_buffer(session), 0, -1, false, draft)
  end
  -- The workspace moves to the new prompt buffer here, before the old one is deleted.
  store.set(session, {})
  old.session_id = nil
  require("agentic.session_registry").destroy(old.session_key)
end

-- options: cwd, agent, permission.
function M.start(options)
  if not M.setup() then
    return nil
  end
  local agent = options.agent or config.options.agent
  local permission = options.permission or config.options.permission
  local cwd = vim.fs.normalize(vim.fn.fnamemodify(options.cwd or vim.fn.getcwd(), ":p"))
  if #cwd > 1 then
    cwd = cwd:gsub("/$", "")
  end
  local fields = vim.tbl_extend("force", git_place(cwd), { agent = agent, permission = permission, cwd = cwd, queue = {} })
  local session = store.add_session(fields)
  open_new(session)
  return session
end

-- Stands in until the agent sends its own title.
local function title_from(text)
  local title = one_line(text)
  return vim.fn.strchars(title) > 48 and vim.fn.strcharpart(title, 0, 47) .. "…" or title
end

-- Returns false when the session cannot take a prompt, so the caller keeps the text.
function M.send(session, text)
  if not session.manager then
    return false
  end
  if session.lost then
    reopen(session)
    if not session.manager then
      return false
    end
  end
  if not session.named and #session.blocks == 0 then
    session.title = title_from(text)
  end
  if session.state == "starting" then
    session.queue[#session.queue + 1] = text
    store.set(session, {})
    return true
  end
  if session.asking_title then
    -- The agent would finish the title before it reads this message. It is asked again after this turn.
    session.manager.agent:stop_generation(session.acp_id)
  end
  -- agentic.nvim adds the git state of the current folder to the first prompt.
  -- After a slash command that text would become part of its arguments, so it waits for the next prompt.
  local manager = session.manager
  local first_message = manager._is_first_message
  local is_command = vim.startswith(text, "/")
  manager._is_first_message = first_message and not is_command
  local folder = vim.uv.cwd()
  vim.uv.chdir(session.cwd)
  local sent = manager:_handle_input_submit(text)
  vim.uv.chdir(folder)
  if is_command then
    manager._is_first_message = first_message
  end
  if not sent then
    return false
  end
  store.add_text(session, "user", text)
  store.begin_turn(session)
  return true
end

function M.answer(session, block, option)
  store.answered(session, block, vim.startswith(option.kind, "reject"))
  session.manager.permission_manager:resolve(block.id, option.optionId)
end

function M.stop(session)
  if session.manager and (session.state == "working" or session.state == "waiting") then
    session.manager:stop_generation()
  end
end

-- Stops the turn and deletes the prompt buffer. The agent keeps its own history of the conversation.
function M.close(session)
  if session.manager then
    require("agentic.session_registry").destroy(session.manager.session_key)
    session.manager = nil
  end
end

-- The prompt buffer that belongs to the session. It already completes slash commands and files.
function M.prompt_buffer(session)
  return session.manager and session.manager.widget.buf_nrs.input
end

return M
