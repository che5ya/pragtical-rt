-- SPDX-License-Identifier: MIT
local assistant = require "plugins.assistant"
local command = require "core.command"
local core = require "core"
local test = require "core.test"
local Conversation = require "plugins.assistant.conversation"
local http = require "core.http"
local json = require "core.json"
local ModelDialog = require "plugins.assistant.ui.modeldialog"

local function test_conversation(agent, project)
  local conversation = Conversation(agent, project)
  conversation.save = function() return true end
  return conversation
end

local function set_test_key()
  local dialog = {
    text = {
      set_password_mode = function(_, enabled) test.ok(enabled) end,
      set_text = function(_, text) test.equal(text, "") end,
    },
    save = { set_label = function() end },
    show = function() end,
    hide = function() end,
    destroy = function() end,
  }
  local original = package.loaded["widget.inputdialog"]
  package.loaded["widget.inputdialog"] = function() return dialog end
  local executed = command.perform("rt-openai:enter-session-key")
  package.loaded["widget.inputdialog"] = original
  test.ok(executed)

  dialog:on_save("sk-test-fixture")
  dialog:on_close()
end

test.after_each(function()
  command.perform("rt-openai:clear-session-key")
end)

test.test("OpenAI probe uses a masked session key only for the official origin", function()
  local agent = assistant.get_agent("openai")()
  test.is_nil(agent:get_headers().Authorization)
  set_test_key()
  agent:configure({ base_url = "https://example.test", tool_calling = true })
  test.equal(agent.base_url, "https://api.openai.com")
  test.is_nil(agent:build_payload(test_conversation(agent, "other-project")).tools)
  test.equal(agent:get_headers().Authorization, "Bearer sk-test-fixture")
  agent.base_url = "https://example.test"
  test.is_nil(agent:get_headers().Authorization)
  agent.base_url = "https://api.openai.com"

  test.ok(command.perform("rt-openai:clear-session-key"))
  test.is_nil(agent:get_headers().Authorization)
end)

test.test("GPT-4.1 conversation omits unsupported reasoning options", function()
  local agent = assistant.get_agent("openai")()
  agent.model = "gpt-4.1"
  agent.reasoning_effort = "low"
  agent:configure({})
  local conversation = test_conversation(agent)
  conversation:add("user", "Hello from the RT test fixture", { autosave = false })
  local payload = agent:build_payload(conversation)
  test.equal(payload.model, "gpt-4.1")
  test.is_nil(payload.reasoning)
  test.equal(#agent:reasoning_options(agent.model), 1)
  test.equal(payload.input[#payload.input].role, "user")
end)

test.test("OpenAI lists account models and applies only the chosen reasoning override", function()
  local agent = assistant.get_agent("openai")()
  agent:configure({ model = "gpt-4.1", reasoning_effort = "low" })
  test.equal(agent.model, "")
  set_test_key()
  local backend = assistant.get_backend("http")()
  local request, models, list_error
  local original = http.get
  http.get = function(url, _, options)
    request = { url = url, authorization = options.headers.Authorization }
    options.on_done(true, nil, {
      data = {
        { id = "gpt-future-test" }, { id = "gpt-future-test" },
        { id = "text-embedding-fixture" }, { id = "omni-moderation-fixture" },
        { id = "gpt-4.1" }, { id = "gpt-fixture-realtime" },
      },
    }, { status = 200 })
  end
  local ok, err = pcall(function()
    backend:list_models(agent, function(success, problem, result)
      list_error = not success and problem or nil
      models = result
    end)
  end)
  http.get = original
  assert(ok, err)
  test.is_nil(list_error)
  test.equal(request.url, "https://api.openai.com/v1/models")
  test.equal(request.authorization, "Bearer sk-test-fixture")
  test.same(models, { "gpt-4.1", "gpt-future-test" })

  local dialog = ModelDialog(models, nil, nil, function(model)
    return agent:reasoning_options(model)
  end)
  dialog:select_model("gpt-future-test")
  dialog:refresh_reasoning_options()
  test.equal(dialog:get_selected_reasoning_effort(), "")
  dialog:select_reasoning_effort("xhigh")
  test.equal(dialog:get_selected_reasoning_effort(), "xhigh")
  dialog:select_model("gpt-4.1")
  dialog:refresh_reasoning_options()
  test.equal(dialog:get_selected_reasoning_effort(), "")
  dialog:on_close()

  local send_error
  backend:send(agent, test_conversation(agent), function(success, problem)
    if not success then send_error = problem end
  end)
  test.equal(send_error, "Choose an OpenAI model with Ctrl+M before sending a message.")

  agent.model = models[2]
  local conversation = test_conversation(agent)
  conversation:add("user", "Hello from RT", { autosave = false })
  test.is_nil(agent:build_payload(conversation).reasoning)
  agent.reasoning_effort = "xhigh"
  local payload = agent:build_payload(conversation)
  test.equal(payload.model, "gpt-future-test")
  test.equal(payload.reasoning.effort, "xhigh")
end)

test.test("Luna receives a streaming request without unsupported sampling options", function()
  set_test_key()
  local agent = assistant.get_agent("openai")()
  agent:configure({})
  agent.model = "gpt-5.6-luna"
  local conversation = test_conversation(agent)
  conversation:add("user", "Say hello in Korean", { autosave = false })
  local backend = assistant.get_backend("http")()
  local request, reply, problem
  local original = http.request
  http.request = function(method, url, options)
    request = { method = method, url = url, body = json.decode(options.body) }
    options.on_header({ status = 200 })
    options.on_chunk('data: {"type":"response.output_text.delta","delta":"안녕"}\r\n\r\n')
    options.on_chunk('data: {"type":"response.output_text.delta","delta":"하세요!"}\r\n\r\n')
    options.on_chunk('data: {"type":"response.completed","response":{"status":"completed"}}\r\n\r\n')
    options.on_done(true, nil, nil, { status = 200 })
  end
  local ok, err = pcall(function()
    backend:send(agent, conversation, function(success, failure, text, meta)
      if not success then problem = failure end
      if success and meta and meta.done then reply = text end
    end)
  end)
  http.request = original
  assert(ok, err)
  test.is_nil(problem)
  test.not_nil(request)
  test.equal(request.method, "POST")
  test.equal(request.url, "https://api.openai.com/v1/responses")
  test.equal(request.body.model, "gpt-5.6-luna")
  test.equal(request.body.input[#request.body.input].content, "Say hello in Korean")
  test.ok(request.body.stream)
  test.is_nil(request.body.temperature)
  test.is_nil(request.body.top_p)
  test.is_nil(request.body.reasoning)
  test.equal(reply, "안녕하세요!")
end)

local smoke_project = EXEDIR .. PATHSEP .. "smoke-project"
local smoke_tool = "read_rt_smoke_sample"

if package.loaded["plugins.rt_openai"] then
  test.test("RT release registers its providers without the validation tools", function()
    local agent = assistant.get_agent("openai")():configure({})
    test.is_nil(assistant.get_agent("codex"))
    test.not_nil(assistant.get_agent("chatgpt_plan"))
    test.ok(command.is_valid("chatgpt-plan:continue-with-chatgpt"))
    test.ok(command.is_valid("cursor-cloud:enter-api-key"))
    test.same(agent:tool_names_for_mode(test_conversation(agent, smoke_project)), {})
    test.not_ok(agent:tool_is_enabled(smoke_tool))
  end)
  return
end

test.test("Smoke read rejects other tools, paths, and arguments", function()
  local agent = assistant.get_agent("openai")():configure({})
  local outside = test_conversation(agent, "other-project")
  local inside = test_conversation(agent, smoke_project)
  test.same(agent:tool_names_for_mode(outside), {})
  test.same(agent:tool_names_for_mode(inside), { smoke_tool })
  agent._assistant_tool_conversation = outside
  test.not_ok(agent:execute_tool({ name = smoke_tool, arguments = { path = "sample.txt" } }))
  agent._assistant_tool_conversation = inside
  test.not_ok(agent:execute_tool({ name = smoke_tool, arguments = { path = "second.txt" } }))
  test.not_ok(agent:execute_tool({ name = smoke_tool, arguments = { path = "sample.txt", extra = true } }))
  test.not_ok(agent:execute_tool({ name = "apply_patch", arguments = {} }))
  test.not_ok(agent:execute_tool({ name = "exec_command", arguments = {} }))
end)

test.test("OpenAI smoke read continues with reasoning, the call and the approved or denied result", function()
  set_test_key()
  local agent = assistant.get_agent("openai")():configure({})
  agent.model = "gpt-5.6-luna"
  local original_request = http.request
  local original_background_thread = core.add_background_thread
  local original_thread = core.add_thread
  local function run_thread(fn)
    fn()
    return "smoke-test-thread"
  end
  core.add_background_thread, core.add_thread = run_thread, run_thread
  local ok, err = pcall(function()
    for _, decision in ipairs({ "allow", "deny" }) do
      local backend = assistant.get_backend("http")()
      local conversation = test_conversation(agent, smoke_project)
      conversation:add("user", "Use the smoke tool to read sample.txt.", { autosave = false })
      local bodies, approval, reply, wire = {}
      http.request = function(method, url, options)
        test.equal(method, "POST")
        test.equal(url, "https://api.openai.com/v1/responses")
        wire = options.body
        table.insert(bodies, json.decode(options.body))
        options.on_header({ status = 200 })
        local function event(data)
          options.on_chunk("data: " .. json.encode(data) .. "\r\n\r\n")
        end
        if #bodies == 1 then
          local reasoning = { type = "reasoning", id = "rs_rt" }
          local call = {
            type = "function_call", id = "fc_rt", call_id = "call_rt",
            name = smoke_tool, arguments = '{"path":"sample.txt"}',
          }
          event({
            type = "response.output_item.done", output_index = 0,
            item = { type = "reasoning", id = "rs_rt", encrypted_content = "opaque-fixture" },
          })
          event({
            type = "response.output_item.added", output_index = 1,
            item = { type = "function_call", id = "fc_rt", call_id = "call_rt", name = smoke_tool, arguments = "" },
          })
          event({
            type = "response.function_call_arguments.done", output_index = 1,
            item_id = "fc_rt", arguments = '{"path":"sample.txt"}',
          })
          event({ type = "response.completed", response = { status = "completed", output = { reasoning, call } } })
        else
          event({ type = "response.output_text.delta", delta = "Test reply" })
          event({ type = "response.completed", response = { status = "completed" } })
        end
        options.on_done(true, nil, nil, { status = 200 })
      end
      backend:send(agent, conversation, function(success, failure, text, meta)
        assert(success, failure)
        if meta and meta.event == "tool_call_request" then approval = meta.request end
        if meta and meta.done then reply = text end
      end)
      test.equal(#bodies, 1)
      test.equal(#bodies[1].tools, 1)
      test.equal(bodies[1].tools[1].name, smoke_tool)
      test.same(bodies[1].include, { "reasoning.encrypted_content" })
      test.not_nil(approval)
      test.equal(approval.call.arguments.path, "sample.txt")
      test.equal(#approval.options, 2)
      backend:resolve_tool_call(agent, conversation, approval, decision, function(success, failure)
        assert(success, failure)
      end)
      test.equal(#bodies, 2)
      local input = bodies[2].input
      local reasoning, call, output = input[#input - 2], input[#input - 1], input[#input]
      test.equal(reasoning.type, "reasoning")
      test.equal(reasoning.id, "rs_rt")
      test.equal(reasoning.encrypted_content, "opaque-fixture")
      test.contains(wire, '"summary":[]')
      test.equal(call.type, "function_call")
      test.equal(call.id, "fc_rt")
      test.equal(call.call_id, "call_rt")
      test.equal(output.type, "function_call_output")
      test.equal(output.call_id, "call_rt")
      if decision == "allow" then
        test.contains(output.output, "RT_SMOKE_FIND")
      else
        test.not_ok(output.output:find("RT_SMOKE_FIND", 1, true))
      end
      test.equal(reply, "Test reply")
      test.not_ok(json.encode(conversation.messages):find("opaque-fixture", 1, true))
      local restored = test_conversation(agent, smoke_project)
      restored.messages = conversation.messages
      local restored_input = agent:build_payload(restored).input
      for _, item in ipairs(restored_input) do
        test.not_ok(item.type == "reasoning" or item.type == "function_call" or item.type == "function_call_output")
      end
    end
  end)
  http.request = original_request
  core.add_background_thread, core.add_thread = original_background_thread, original_thread
  assert(ok, err)
end)
