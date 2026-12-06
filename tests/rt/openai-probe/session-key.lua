-- SPDX-License-Identifier: MIT
local assistant = require "plugins.assistant"
local command = require "core.command"
local test = require "core.test"
local Conversation = require "plugins.assistant.conversation"
local http = require "core.http"
local json = require "core.json"
local ModelDialog = require "plugins.assistant.ui.modeldialog"

local function set_test_key()
  local dialog = {
    text = {
      set_password_mode = function(_, enabled) test.ok(enabled) end,
      set_text = function(_, text) test.equal(text, "") end,
    },
    save = { set_label = function() end },
    show = function() end,
    hide = function() end,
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
  test.not_ok(agent.capabilities.tool_calling)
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
  local conversation = Conversation(agent)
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
  backend:send(agent, Conversation(agent), function(success, problem)
    if not success then send_error = problem end
  end)
  test.equal(send_error, "Choose an OpenAI model with Ctrl+M before sending a message.")

  agent.model = models[2]
  local conversation = Conversation(agent)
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
  local conversation = Conversation(agent)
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
