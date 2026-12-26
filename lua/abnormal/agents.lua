-- The only file that talks to agentic.nvim. Events go into the store, answers go back to the agent.
--
-- agentic.nvim's public hooks leave out tool calls and stay silent while an old session is replayed.
-- SessionManager:_build_handlers sees every event, so that function is wrapped. It is private,
-- which is why lazy.lua pins the version.
local config = require("abnormal.config")
local edits = require("abnormal.edits")
local page_notes = require("abnormal.page_notes")
local permissions = require("abnormal.permissions")
local store = require("abnormal.store")

local M = {}

local required = {
  ["agentic"] = { "setup" },
  ["agentic.session_registry"] = { "create", "destroy" },
  ["agentic.session_manager"] = { "_build_handlers", "destroy", "_handle_input_submit", "on_session_ready", "stop_generation" },
  ["agentic.acp.agent_instance"] = { "get_instance" },
  ["agentic.acp.slash_commands"] = { "setCommands" },
  ["agentic.ui.file_list"] = { "add" },
  ["agentic.ui.permission_manager"] = { "resolve" },
  ["agentic.utils.logger"] = { "notify" },
  ["agentic.ui.window_decoration"] = { "render_header" },
  ["agentic.acp.acp_client"] = { "_send_request", "_set_state", "is_connected", "load_session", "reconnect", "send_prompt", "set_config_option", "set_mode", "stop_generation" },
}

local max_title_requests = 3

-- The workspace answers these itself, so they are in the menu of every agent. agentic.nvim adds /new.
local own_commands = {
  { name = "model", description = "Choose the model of this session" },
  { name = "agent", description = "New session with another agent" },
}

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
    fields.edits = edits.from_call(call, not session.restoring and session.cwd or nil)
    fields.path = fields.path or fields.edits and fields.edits[1].path
  end
  store.tool(session, call.tool_call_id, fields)
end

local function one_line(text)
  return vim.trim((text:gsub("%s+", " ")))
end

-- Agents describe the model, and newer ones also the mode, as one of several options.
local function find_option(options, category)
  for _, option in ipairs(options or {}) do
    if option.category == category or option.id == category then
      return option
    end
  end
  return {}
end

local function name_of_model(option)
  for _, model in ipairs(option.options or {}) do
    if model.value == option.currentValue then
      return model.name
    end
  end
  return option.currentValue
end

-- agentic.nvim adds a description of the folder to the first message, and each agent stores it in its own way.
local environment_titles = { '<context ref="agentic://environment">', "Content of agentic://environment:", "agentic://environment" }

local function without_environment(text)
  local before = text:match("^(.-)%s*<environment_info>\n%- Platform: ")
  for _, title in ipairs(before and environment_titles or {}) do
    if vim.endswith(before, title) then
      before = before:sub(1, -#title - 1):gsub("%s+$", "")
    end
  end
  return before or text
end

local text_kinds = { agent_message_chunk = "text", agent_thought_chunk = "thought" }

local function on_update(session, update, replaying)
  local kind = text_kinds[update.sessionUpdate]
  if update.sessionUpdate == "user_message_chunk" and replaying then
    kind = "user"
  end
  if kind and update.content and update.content.text then
    store.append(session, kind, update.content.text)
    if kind == "user" then
      local block = session.blocks[#session.blocks]
      block.lines = vim.split(without_environment(table.concat(block.lines, "\n")), "\n", { plain = true })
    end
  elseif update.sessionUpdate == "usage_update" then
    store.set(session, { usage = { used = update.used, size = update.size } })
  elseif update.sessionUpdate == "session_info_update" and type(update.title) == "string" and update.title ~= "" then
    store.set(session, { title = one_line(update.title), named = true })
  elseif update.sessionUpdate == "current_mode_update" then
    session.mode = update.currentModeId
  elseif update.sessionUpdate == "config_option_update" then
    session.mode = find_option(update.configOptions, "mode").currentValue or session.mode
    local model = find_option(update.configOptions, "model")
    -- While a session opens, this is the default of the agent and not a choice.
    if model.currentValue and session.state ~= "starting" then
      session.chosen_model = session.chosen_model and model.currentValue
      store.set(session, { model = name_of_model(model) })
    end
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

-- One process serves every session with the same arguments.
local function provider_name(agent, permission)
  local rule = permissions.rule(agent, permission)
  return "abnormal-" .. agent .. (rule and rule.args and "-" .. permission or "")
end

-- The integrations that herdr installs in agents would report over the state of the whole workspace.
local function agent_environment(agent)
  return vim.tbl_extend("force", vim.env.HERDR_PANE_ID and { HERDR_PANE_ID = "" } or {}, agent.env or {})
end

local function providers()
  local result = {}
  for name, agent in pairs(config.options.agents) do
    for permission, rule in pairs(agent.permissions) do
      result[provider_name(name, permission)] = {
        name = name,
        command = agent.command,
        args = rule.args or agent.args,
        env = agent_environment(agent),
      }
    end
  end
  return result
end

-- Arguments that need some preparation are made when the agent is about to start.
local function prepare_provider(name)
  local provider = require("agentic.config").acp_providers[name]
  if type(provider.args) == "function" then
    provider.args = provider.args()
  end
end

local ready = false

-- Returns false after telling the user what is wrong.
function M.setup()
  if ready then
    return true
  end
  local missing = missing_functions()
  if #vim.api.nvim_get_runtime_file("lua/agentic/init.lua", false) == 0 then
    vim.notify("agentic.nvim is not installed. Run :Lazy update abnormal.nvim, then start Neovim again.", vim.log.levels.ERROR)
    return false
  end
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

  -- agentic.nvim also ends sessions by itself, for example when an agent does not start. Deleting the prompt
  -- buffer would close its window, so the workspace shows something else first.
  local destroy = manager.destroy
  function manager:destroy()
    for _, session in ipairs(store.sessions) do
      if session.manager == self then
        session.manager = nil
        store.set(session, {})
      end
    end
    return destroy(self)
  end

  local slash_commands = require("agentic.acp.slash_commands")
  local set_commands = slash_commands.setCommands
  function slash_commands.setCommands(buf, commands)
    local others = vim.tbl_filter(function(command)
      return command.name ~= "model" and command.name ~= "agent"
    end, commands)
    set_commands(buf, vim.list_extend(vim.deepcopy(own_commands), others))
  end

  -- The workspace draws its own bars. Two writers on one bar would take turns and flicker.
  require("agentic.ui.window_decoration").render_header = function() end

  -- Agents add their own notifications to ACP, and the bars already show the mode.
  local logger = require("agentic.utils.logger")
  local notify = logger.notify
  function logger.notify(message, level, opts)
    local title = opts and opts.title or ""
    if not vim.startswith(message, "Unknown notification method") and not title:find("changed$") then
      notify(message, level, opts)
    end
  end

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

-- Text that could not be sent goes back to the prompt.
local function return_text(session, texts)
  local buf = M.prompt_buffer(session)
  if not buf or #texts == 0 then
    return
  end
  local lines = vim.split(table.concat(texts, "\n"), "\n", { plain = true })
  local draft = vim.api.nvim_buf_get_lines(buf, 0, -1, false)
  if table.concat(draft) ~= "" then
    vim.list_extend(lines, draft)
  end
  vim.api.nvim_buf_set_lines(buf, 0, -1, false, lines)
end

local function send_queue(session)
  local queue = session.queue
  session.queue = {}
  return_text(session, vim.tbl_filter(function(text)
    return not M.send(session, text)
  end, queue))
end

local function become_ready(session)
  store.set(session, { state = "idle" })
  if session.restoring then
    store.finish_restoring(session)
  end
  send_queue(session)
end

-- The models to choose from as { value, name }, the current value, or an empty list when the agent offers none.
function M.models(session)
  local option = session.manager and session.manager.config_options.model or {}
  return option.options or {}, option.currentValue
end

-- done(problem) is not called when the session has moved to another process in the meantime.
local function request_model(session, model, done)
  local manager = session.manager
  local option = manager.config_options.model
  local request = { sessionId = session.acp_id, configId = option.id, value = model }
  manager.agent:set_config_option(request, vim.schedule_wrap(function(result, problem)
    if session.manager ~= manager then
      return
    elseif problem then
      vim.notify(("%s did not switch to %s. %s"):format(session.agent, model, problem.message or ""), vim.log.levels.ERROR)
    else
      option.currentValue = model
      if result and result.configOptions then
        manager.config_options:set_options(result.configOptions)
      end
      session.chosen_model = model
      session.model = name_of_model(manager.config_options.model or option)
    end
    done()
  end))
end

-- Returns false while a turn is running or the agent is starting.
function M.set_model(session, model)
  if session.state == "working" or session.state == "waiting" or session.state == "starting" then
    return false
  elseif session.lost then
    session.chosen_model = model
    return true
  end
  local state = session.state
  -- A message sent from here on waits for the new model.
  store.set(session, { state = "starting" })
  request_model(session, model, function()
    store.set(session, { state = state })
    send_queue(session)
  end)
  return true
end

-- Some agents go back to their default model when they load a session.
local function restore_model(session, done)
  local models, current = M.models(session)
  if session.chosen_model and session.chosen_model ~= current and #models > 0 then
    request_model(session, session.chosen_model, done)
  else
    done()
  end
end

-- nil when the session is already in the right mode.
local function needed_mode(session)
  local rule = permissions.rule(session.agent, session.permission)
  local mode = rule.mode or session.own_mode
  return mode ~= session.mode and mode or nil
end

-- Nothing is sent before the agent confirms the mode, so a session that should ask never runs without asking.
local function set_mode(session, mode)
  store.set(session, { state = "starting" })
  local manager = session.manager
  local done = vim.schedule_wrap(function(_, problem)
    if session.manager ~= manager then
      return
    elseif problem then
      local label = permissions.labels[session.permission]
      store.finish_turn(session, ("%s did not switch to \"%s\", so nothing was sent. %s"):format(session.agent, label, problem.message or ""))
      return_text(session, session.queue)
      session.queue = {}
      return
    end
    session.mode = mode
    become_ready(session)
  end)
  local option = manager.config_options.mode
  if option then
    manager.agent:set_config_option({ sessionId = session.acp_id, configId = option.id, value = mode }, done)
  else
    manager.agent:set_mode(session.acp_id, mode, done)
  end
end

-- Creates the agentic.nvim session. spec says whether it is new or loaded from the agent's history.
local function open(session, spec, on_failure)
  session.provider = provider_name(session.agent, session.permission)
  prepare_provider(session.provider)
  local client = require("agentic.acp.agent_instance").get_instance(session.provider)
  if client and not client:is_connected() then
    client:reconnect()
  end
  creating = session
  local ok, manager = pcall(require("agentic.session_registry").create, session.provider, spec)
  creating = nil
  if not ok or not manager then
    store.finish_turn(session, ("Could not start %s. Check that it is installed and runs in a terminal."):format(session.agent))
    return
  end

  session.manager = manager
  manager:on_session_ready(function()
    session.acp_id = manager.session_id
    session.reopening = false
    session.mode = manager.config_options:get_mode_id()
    -- The mode of the agent's own config, to go back to.
    session.own_mode = session.own_mode or session.mode
    session.model = name_of_model(manager.config_options.model or {})
    restore_model(session, function()
      local mode = needed_mode(session)
      if mode then
        set_mode(session, mode)
      else
        become_ready(session)
      end
    end)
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

-- Opens the same conversation again, in a process that was restarted or has another permission.
local function reopen(session)
  local old = session.manager
  local draft = vim.api.nvim_buf_get_lines(M.prompt_buffer(session), 0, -1, false)
  session.lost = false
  session.asking_title = false
  session.state = "starting"
  if #session.blocks == 0 then
    open_new(session)
  else
    session.reopening = true
    open(session, { kind = "load", session_id = session.acp_id, title = session.title }, function()
      session.reopening = false
      store.add_text(session, "error", session.agent .. " could not reopen this conversation, so it starts without the messages above.")
      session.state = "starting"
      open_new(session)
    end)
  end
  if session.manager then
    vim.api.nvim_buf_set_lines(M.prompt_buffer(session), 0, -1, false, draft)
  end
  -- The workspace moves to the new prompt buffer here, before the old one is deleted.
  store.set(session, {})
  old.session_id = nil
  require("agentic.session_registry").destroy(old.session_key)
end

-- Opens a session of an earlier run of Neovim. The agent sends the whole conversation again.
-- Returns false after telling the user why nothing was started.
function M.resume(session)
  if not M.setup() then
    return false
  elseif vim.fn.isdirectory(session.cwd) == 0 then
    vim.notify(session.cwd .. " no longer exists, so this session cannot go on", vim.log.levels.WARN)
    return false
  end
  session.blocks = {}
  session.restoring = true
  store.set(session, { state = "starting" })
  open(session, { kind = "load", session_id = session.acp_id, title = session.title }, function()
    store.finish_turn(session, session.agent .. " could not open this conversation. Press Enter on it in the sessions panel to try again.")
  end)
  return true
end

-- An agent keeps an open session in memory, and would not notice that another process continued it.
local function close_at_agent(session, callback)
  local client = session.manager.agent
  local capabilities = client.agent_capabilities and client.agent_capabilities.sessionCapabilities
  if session.acp_id and not session.lost and capabilities and capabilities.close then
    client:_send_request("session/close", { sessionId = session.acp_id }, callback)
  else
    callback()
  end
end

local function move_to_other_process(session)
  store.set(session, { state = "starting" })
  close_at_agent(session, vim.schedule_wrap(function()
    -- The user may have closed the session in the meantime.
    if session.manager then
      reopen(session)
    end
  end))
end

-- options: cwd, agent, permission.
function M.start(options)
  if not M.setup() then
    return nil
  end
  local agent = options.agent or config.options.agent
  if not config.options.agents[agent] then
    vim.notify("abnormal.nvim: there is no agent named " .. agent, vim.log.levels.ERROR)
    return nil
  end
  local permission = options.permission or permissions.default(agent)
  if not permissions.rule(agent, permission) then
    vim.notify(("abnormal.nvim: %s has no setting for the permission %s"):format(agent, permission), vim.log.levels.ERROR)
    return nil
  end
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
  local title = one_line(page_notes.summary(text))
  return vim.fn.strchars(title) > 48 and vim.fn.strcharpart(title, 0, 47) .. "…" or title
end

-- Returns false when the session cannot take a prompt, so the caller keeps the text.
function M.send(session, text)
  if not session.manager then
    return false
  end
  if not session.named and #session.blocks == 0 then
    session.title = title_from(text)
  end
  if session.state == "starting" then
    session.queue[#session.queue + 1] = text
    store.set(session, {})
    return true
  end
  local other_process = session.provider ~= provider_name(session.agent, session.permission)
  local mode = needed_mode(session)
  if session.lost or other_process or mode then
    session.queue[#session.queue + 1] = text
    if session.lost or other_process then
      move_to_other_process(session)
    else
      set_mode(session, mode)
    end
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
  for _, picture in ipairs(page_notes.pictures_in(text)) do
    manager.file_list:add(picture)
  end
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

-- The agent switches when the next message is sent, so going through the settings starts nothing.
-- Returns false while a turn is running, because that turn would go on with the old one.
function M.set_permission(session, permission)
  if session.state == "working" or session.state == "waiting" then
    return false
  end
  store.set(session, { permission = permission })
  return true
end

-- Agents whose command is installed.
function M.available()
  local names = vim.tbl_filter(function(name)
    return vim.fn.executable(config.options.agents[name].command) == 1
  end, vim.tbl_keys(config.options.agents))
  table.sort(names)
  return names
end

-- Stops the turn and deletes the prompt buffer. The agent keeps its own history of the conversation.
function M.close(session)
  if session.manager then
    close_at_agent(session, function() end)
    require("agentic.session_registry").destroy(session.manager.session_key)
    session.manager = nil
  end
end

-- The prompt buffer that belongs to the session. It already completes slash commands and files.
function M.prompt_buffer(session)
  return session.manager and session.manager.widget.buf_nrs.input
end

return M
