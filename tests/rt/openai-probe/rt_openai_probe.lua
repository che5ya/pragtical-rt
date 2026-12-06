-- mod-version: 3.16 -- priority: 110
-- SPDX-License-Identifier: MIT
-- Shared by the RT release and the OpenAI device validation package.
local validation_profile = (...) == "plugins.rt_openai_probe"
local assistant = require "plugins.assistant"
local command = require "core.command"
local common = require "core.common"
local config = require "core.config"
local core = require "core"
local json = require "core.json"
local jsonutil = require "plugins.assistant.jsonutil"
local permission = require "plugins.assistant.permission"
local tool_context = require "plugins.assistant.tool_context"

local openai = assert(assistant.get_agent("openai"))
local HttpBackend = assert(assistant.get_backend("http"))
local endpoint = "https://api.openai.com"
local smoke_project = validation_profile
  and common.normalize_path(EXEDIR .. PATHSEP .. "smoke-project")
local smoke_tool = "read_rt_smoke_sample"
local smoke_filename = "sample.txt"
local smoke_contents = "Pragtical RT editor smoke fixture\n한글 표시와 입력을 확인합니다.\nRT_SMOKE_FIND\n"
local session_key
local tool_contexts = setmetatable({}, { __mode = "k" })
local m4_edit = validation_profile and os.getenv("PRAGTICAL_RT_M4_VALIDATION") == "1"
  and require "plugins.rt_m4_validation.edit"

local function report_m4(status)
  local report = io.open(EXEDIR .. PATHSEP .. "m4-validation.txt", "ab")
  if report then
    report:write(status .. "\r\n")
    report:close()
  end
end

local effort_levels = { "minimal", "low", "medium", "high", "xhigh", "max" }
local valid_effort = {}
for _, level in ipairs(effort_levels) do valid_effort[level] = true end

local non_chat_prefixes = {
  "text-embedding-", "omni-moderation-", "text-moderation-",
  "whisper-", "tts-", "gpt-image-", "dall-e-", "sora-",
  "babbage-", "davinci-", "text-search-",
}

local function is_chat_candidate(model)
  for _, prefix in ipairs(non_chat_prefixes) do
    if model:sub(1, #prefix) == prefix then return false end
  end
  return not (model:find("-embedding", 1, true)
    or model:find("-moderation", 1, true)
    or model:find("-audio", 1, true)
    or model:find("-realtime", 1, true)
    or model:find("-transcribe", 1, true)
    or model:find("-tts", 1, true))
end

local function accepts_reasoning_override(model)
  if not model or model == "" then return false end
  local base = model:match("^ft:([^:]+):") or model
  return not (base == "gpt-4" or base:match("^gpt%-4[.o%-]") or base:match("^gpt%-3%.5"))
end

assistant.register_agent("openai", function()
  local agent = openai()
  local configure, parse_models = agent.configure, agent.parse_models_response
  local parse_stream_event, parse_tool_calls = agent.parse_stream_event, agent.parse_tool_calls
  local parse_stream_tool_calls = agent.parse_stream_tool_call_deltas
  local build_payload = agent.build_payload
  local current_tool_context
  local completed_reasoning = {}
  local invalid_stream_data
  agent.model = ""
  agent.reasoning_effort = ""
  function agent:configure(settings)
    local model, effort = self.model, self.reasoning_effort
    configure(self, common.merge(settings or {}, { tool_calling = true }))
    self.base_url = endpoint
    self.model, self.reasoning_effort = model, effort
    return self
  end
  local function can_read_smoke_sample(conversation)
    return validation_profile and conversation and conversation.project_dir == smoke_project
      and not permission.autopilot(agent, conversation)
  end
  local function can_edit_m4(conversation)
    return m4_edit and can_read_smoke_sample(conversation)
      and agent:normalize_collaboration_mode(conversation.collaboration_mode) ~= "plan"
  end
  function agent:tool_names_for_mode(conversation)
    if can_edit_m4(conversation) then return { smoke_tool, m4_edit.name } end
    return can_read_smoke_sample(conversation) and { smoke_tool } or {}
  end
  function agent:tool_is_enabled(name)
    return validation_profile and (name == smoke_tool or (m4_edit and name == m4_edit.name))
  end
  if m4_edit then
    local tool = m4_edit.tool(smoke_project, can_edit_m4)
    local apply, display = tool.callback, agent.tool_call_display
    tool.callback = function(args)
      local ok, result = apply(args)
      report_m4(ok and "LIVE FIXTURE EDIT PASS" or "LIVE FIXTURE EDIT FAILED")
      return ok, result
    end
    agent:register_tool(m4_edit.name, tool)
    function agent:tool_call_display(call)
      if call.name == m4_edit.name and m4_edit.valid(call.arguments) then
        return "Review both M4 fixture changes before approving.\n\n```diff\n" .. m4_edit.diff() .. "\n```"
      end
      return display(self, call)
    end
  end
  if validation_profile then
    agent:register_tool(smoke_tool, {
      description = "Read the bundled sample.txt to confirm the RT smoke project can read a file.",
      params = { { name = "path", type = "string", enum = { smoke_filename } } },
      additional_properties = false,
      callback_arguments = true,
      read_only = true,
      requires_approval = function() return true end,
      allow_session_approval = false,
      callback = function(args)
        if not can_read_smoke_sample(tool_context.active_conversation())
          or type(args) ~= "table" or args.path ~= smoke_filename
          or next(args) ~= "path" or next(args, "path") ~= nil
        then
          return false, "This test can read only sample.txt in the bundled smoke project."
        end
        -- The path is constant. Return bytes only if they match the public test file.
        local path = smoke_project .. PATHSEP .. smoke_filename
        local directory, info = system.get_file_info(smoke_project), system.get_file_info(path)
        if not directory or directory.symlink or not info or info.type ~= "file" then
          return false, "The bundled sample.txt is unavailable."
        end
        if info.size ~= #smoke_contents then return false, "The bundled sample.txt was changed." end
        local file = io.open(path, "rb")
        if not file then return false, "The bundled sample.txt could not be opened." end
        local contents = file:read(#smoke_contents + 1)
        file:close()
        if contents ~= smoke_contents then return false, "The bundled sample.txt was changed." end
        return true, contents
      end,
    })
  end
  function agent:get_api_key()
    if self.base_url == endpoint then return session_key end
  end
  function agent:configured_reasoning_effort()
    if accepts_reasoning_override(self.model) and valid_effort[self.reasoning_effort] then
      return self.reasoning_effort
    end
  end
  -- Sampling controls are not supported across the selectable Responses models.
  for _, name in ipairs({ "build_compact_payload", "build_title_payload" }) do
    local build = agent[name]
    agent[name] = function(self, ...)
      local payload = build(self, ...)
      payload.temperature, payload.top_p = nil, nil
      return payload
    end
  end
  function agent:build_payload(conversation)
    local payload = build_payload(self, conversation)
    payload.temperature, payload.top_p = nil, nil
    local context = tool_contexts[conversation] or {}
    tool_contexts[conversation] = context
    current_tool_context, completed_reasoning = context, {}
    invalid_stream_data = nil
    if payload.tools then payload.include = { "reasoning.encrypted_content" } end

    local input, call_ids = {}, {}
    for _, item in ipairs(payload.input) do
      if item.type == "function_call" then
        local reasoning = context[item.call_id]
        -- A reopened session may contain calls whose in-memory context has expired.
        if reasoning then
          for _, reasoning_item in ipairs(reasoning) do
            table.insert(input, reasoning_item)
          end
          call_ids[item.call_id] = true
          table.insert(input, item)
        end
      elseif item.type ~= "function_call_output" or call_ids[item.call_id] then
        table.insert(input, item)
      end
    end
    payload.input = input
    return payload
  end

  local function remember_tool_context(response)
    if not current_tool_context or type(response) ~= "table" or type(response.output) ~= "table" then return end
    local reasoning = {}
    for _, item in ipairs(response.output) do
      if type(item) == "table" and item.type == "reasoning" and type(item.id) == "string" then
        table.insert(reasoning, {
          type = "reasoning",
          id = item.id,
          summary = jsonutil.empty_array,
          encrypted_content = completed_reasoning[item.id] or item.encrypted_content,
        })
      elseif type(item) == "table" and item.type == "function_call" and type(item.call_id) == "string" then
        current_tool_context[item.call_id] = reasoning
        reasoning = {}
      end
    end
  end
  function agent:parse_stream_event(data)
    if type(data) == "string" and data ~= "" and data ~= "[DONE]" then
      local ok, event = pcall(json.decode, data)
      if not ok or type(event) ~= "table" then
        invalid_stream_data = data
        return nil, false, nil, { message = "Invalid or incomplete JSON event in OpenAI Responses stream" }
      end
      if event.type == "response.output_item.done" and type(event.item) == "table"
        and event.item.type == "reasoning" and type(event.item.id) == "string"
      then
        completed_reasoning[event.item.id] = event.item.encrypted_content
      elseif event.type == "response.completed" then
        remember_tool_context(event.response)
        completed_reasoning = {}
      end
    end
    return parse_stream_event(self, data)
  end
  function agent:parse_stream_tool_call_deltas(data)
    if invalid_stream_data and data == invalid_stream_data then return {}, false end
    return parse_stream_tool_calls(self, data)
  end
  function agent:parse_tool_calls(response)
    remember_tool_context(response)
    return parse_tool_calls(self, response)
  end
  function agent:reasoning_options(model)
    local options = { { label = "API default", value = "" } }
    if accepts_reasoning_override(model) then
      for _, level in ipairs(effort_levels) do
        options[#options + 1] = { label = level, value = level }
      end
    end
    return options
  end
  function agent:parse_models_response(result)
    local models, seen = {}, {}
    for _, model in ipairs(parse_models(self, result)) do
      if not seen[model] and is_chat_candidate(model) then
        models[#models + 1] = model
        seen[model] = true
      end
    end
    return models
  end
  return agent
end)

assistant.register_backend("http", function()
  local backend = HttpBackend()
  local list_models, send = backend.list_models, backend.send
  if m4_edit then
    local resolve = backend.resolve_tool_call
    function backend:resolve_tool_call(agent, conversation, request, decision, callback)
      local pending = self.pending_tool_call
      if pending and pending.conversation == conversation and pending.call.name == m4_edit.name then
        report_m4(decision == "allow" and "LIVE FIXTURE EDIT APPROVED" or "LIVE FIXTURE EDIT DENIED")
      end
      return resolve(self, agent, conversation, request, decision, callback)
    end
  end
  function backend:list_models(agent, callback)
    if agent.name == "openai" and not agent:get_api_key() then
      callback(false, "Set your OpenAI session key before listing models.")
      return
    end
    return list_models(self, agent, callback)
  end
  function backend:send(agent, conversation, callback)
    if agent.name == "openai" then
      local err
      if not agent:get_api_key() then
        err = "Set your OpenAI session key before sending a message."
      elseif not agent.model or agent.model == "" then
        err = "Choose an OpenAI model with Ctrl+M before sending a message."
      end
      if err then
        conversation:set_status("error", { autosave = false })
        callback(false, err)
        return
      end
      if m4_edit and conversation.project_dir == smoke_project then
        local complete = callback
        callback = function(ok, failure, text, meta)
          if ok and meta and meta.event == "tool_call_request"
            and meta.request and meta.request.call and meta.request.call.name == m4_edit.name
          then
            report_m4("LIVE DIFF APPROVAL REQUEST")
          elseif ok and meta and meta.done then
            report_m4("LIVE OPENAI RESPONSE PASS")
          elseif not ok then
            local status = meta and meta.info and tonumber(meta.info.status)
            report_m4("LIVE OPENAI RESPONSE FAILED" .. (status and (" HTTP " .. status) or ""))
          end
          return complete(ok, failure, text, meta)
        end
      end
    end
    return send(self, agent, conversation, callback)
  end
  return backend
end)

local settings = config.plugins.assistant
settings.agent = "openai"
settings.log_raw_messages = false
settings.log_protocol = false
settings.debug = false
settings.generate_conversation_titles = false
settings.fetch_model_metadata = false
settings.auto_compact = false
settings.web_search_tools = false
settings.mcp.enabled = false

if not validation_profile then
  assistant.unregister_agent("codex")
end

command.add(nil, {
  ["rt-openai:enter-session-key"] = function()
    local InputDialog = require "widget.inputdialog"
    local dialog = InputDialog("OpenAI API Key", "Key stays in this editor session.", "")
    dialog.text:set_password_mode(true)
    dialog.save:set_label("Use for this session")
    function dialog:on_save(value)
      local key = value:match("^%s*(sk%-[%w_%-]+)%s*$")
      if not key then
        core.error("OpenAI: enter a valid API key")
        return
      end
      session_key = key
      core.log("OpenAI session key is set.")
    end
    function dialog:on_close()
      self.text:set_text("")
      self:hide()
      self:destroy()
    end
    dialog:show()
  end,
  ["rt-openai:clear-session-key"] = function()
    session_key = nil
    core.log("OpenAI session key cleared.")
  end,
})

if not validation_profile then
  core.menu_view:register({ "tools", "assistant" }, {
    { id = "openai-key", text = "OpenAI API Key", items = {
      { id = "enter", text = "Enter Session Key...", command = "rt-openai:enter-session-key" },
      { id = "clear", text = "Clear Session Key", command = "rt-openai:clear-session-key" },
    } },
  }, "rt-openai")
end
