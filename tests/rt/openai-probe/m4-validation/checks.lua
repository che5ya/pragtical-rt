-- SPDX-License-Identifier: MIT
local core = require "core"
local test = require "core.test"
local common = require "core.common"
local http = require "core.http"
local json = require "core.json"
local assistant = require "plugins.assistant"
local Conversation = require "plugins.assistant.conversation"
local edit = require "plugins.rt_m4_validation.edit"

local root
local function write(path, contents)
  local file = assert(io.open(path, "wb"))
  assert(file:write(contents))
  assert(file:close())
end

local function read(path)
  local file = assert(io.open(path, "rb"))
  local contents = file:read("*a")
  file:close()
  return contents
end

local function not_cancelled() return false end

test.after_each(function()
  if root then
    common.rm(root, true)
    root = nil
  end
end)

local function make_fixtures()
  local temp = EXEDIR .. PATHSEP .. "m4-selftest-" .. os.time() .. "-" .. math.random(0, 0xffffff)
  assert(system.mkdir(temp))
  root = temp
  for _, fixture in ipairs(edit.fixtures) do
    write(root .. PATHSEP .. fixture.name, edit.contents(fixture, "pending"))
  end
  write(root .. PATHSEP .. "untouched.txt", "untouched\n")
  return root
end

test.test("The M4 preview predicts both changes and only the two fixtures are written", function()
  local folder = make_fixtures()
  test.contains(edit.diff(), "+++ b/m4-a.txt")
  test.contains(edit.diff(), "+++ b/m4-b.txt")
  test.contains(edit.diff(), "-state: pending\n+state: reviewed")
  test.not_ok(edit.valid({ state = "reviewed", path = "untouched.txt" }))
  test.ok(edit.apply(folder, not_cancelled))
  test.ok(edit.matches(folder, "reviewed"))
  test.equal(read(folder .. PATHSEP .. "untouched.txt"), "untouched\n")
end)

test.test("Cancellation before publishing preserves both originals", function()
  local folder = make_fixtures()
  local checks = 0
  local ok = edit.apply(folder, function()
    checks = checks + 1
    return checks == 2
  end)
  test.not_ok(ok)
  test.ok(edit.matches(folder, "pending"))
  test.is_nil(system.get_file_info(folder .. PATHSEP .. "m4-transaction"))
end)

test.test("A disk change or an unsaved buffer blocks both fixture edits", function()
  local folder = make_fixtures()
  local first, second = folder .. PATHSEP .. "m4-a.txt", folder .. PATHSEP .. "m4-b.txt"
  local doc = { abs_filename = first, is_dirty = function() return true end }
  table.insert(core.docs, doc)
  local ran, ok, err = pcall(edit.apply, folder, not_cancelled)
  table.remove(core.docs, #core.docs)
  assert(ran, ok)
  test.not_ok(ok)
  test.equal(err, "fixture has unsaved edits")
  test.ok(edit.matches(folder, "pending"))
  write(second, "external edit\n")
  ok, err = edit.apply(folder, not_cancelled)
  test.not_ok(ok)
  test.equal(err, "fixture changed since preview")
  test.equal(read(first), edit.contents(edit.fixtures[1], "pending"))
  test.equal(read(second), "external edit\n")
end)

test.test("A locked fixture prevents both writes", function()
  local folder = make_fixtures()
  local open = io.open
  io.open = function(path, mode)
    if path == folder .. PATHSEP .. "m4-b.txt" and mode == "r+b" then return nil end
    return open(path, mode)
  end
  local ran, ok, err = pcall(edit.apply, folder, not_cancelled)
  io.open = open
  assert(ran, ok)
  test.not_ok(ok)
  test.equal(err, "fixture is read-only or locked")
  test.ok(edit.matches(folder, "pending"))
end)

test.test("Failure publishing the second file restores both originals", function()
  local folder = make_fixtures()
  local rename = os.rename
  os.rename = function(from, to)
    if from:sub(-12) == "m4-b.txt.new" then return nil, "injected write error" end
    return rename(from, to)
  end
  local ran, ok, err = pcall(edit.apply, folder, not_cancelled)
  os.rename = rename
  assert(ran, ok)
  test.not_ok(ok)
  test.equal(err, "could not publish fixture edit")
  test.ok(edit.matches(folder, "pending"))
  test.is_nil(system.get_file_info(folder .. PATHSEP .. "m4-transaction"))
end)

local function provider()
  local agent = assistant.get_agent("openai")():configure({})
  agent.model = "gpt-5.6-luna"
  function agent:get_api_key() return "sk-m4-local-test" end
  return agent, assistant.get_backend("http")()
end

local function test_conversation(agent, project)
  local conversation = Conversation(agent, project)
  conversation.save = function() return true end
  return conversation
end

local function sse(data)
  return "data: " .. json.encode(data) .. "\r\n\r\n"
end

local function with_mock_request(run)
  local request, add_thread, add_background_thread = http.request, core.add_thread, core.add_background_thread
  local function immediate(fn) fn(); return "m4-local-test" end
  core.add_thread, core.add_background_thread = immediate, immediate
  local ok, err = pcall(run)
  http.request, core.add_thread, core.add_background_thread = request, add_thread, add_background_thread
  assert(ok, err)
end

test.test("Assistant denial of a two-file edit sends a denial and preserves originals", function()
  local folder = make_fixtures()
  local agent, backend = provider()
  local conversation = test_conversation(agent, folder)
  agent:register_tool(edit.name, edit.tool(folder, function(active) return active == conversation end))
  function agent:tool_names_for_mode() return { edit.name } end
  function agent:tool_is_enabled(name) return name == edit.name end
  conversation:add("user", "Apply the recorded fixture edit.", { autosave = false })
  with_mock_request(function()
    local approval, request_count = nil, 0
    http.request = function(_, _, options)
      request_count = request_count + 1
      options.on_header({ status = 200 })
      local response = { status = "completed" }
      if request_count == 1 then
        local call = {
          type = "function_call", name = edit.name, id = "fc_m4", call_id = "call_m4",
          arguments = '{"state":"reviewed"}',
        }
        options.on_chunk(sse({ type = "response.output_item.done", output_index = 0, item = call }))
        response.output = { call }
      else
        local input = json.decode(options.body).input
        test.equal(input[#input].type, "function_call_output")
        test.equal(input[#input].call_id, "call_m4")
        test.contains(input[#input].output:lower(), "denied")
      end
      options.on_chunk(sse({ type = "response.completed", response = response }))
      options.on_done(true, nil, nil, { status = 200 })
    end
    backend:send(agent, conversation, function(ok, err, _, meta)
      assert(ok, err)
      if meta and meta.event == "tool_call_request" then approval = meta.request end
    end)
    test.not_nil(approval)
    test.equal(request_count, 1)
    test.ok(edit.matches(folder, "pending"))
    backend:resolve_tool_call(agent, conversation, approval, "deny", function(ok, err) assert(ok, err) end)
    test.equal(request_count, 2)
    test.ok(edit.matches(folder, "pending"))
  end)
end)

test.test("OpenAI streaming reports HTTP and interrupted responses and recovers", function()
  local agent, backend = provider()
  local function request_result()
    local result
    backend:send(agent, test_conversation(agent, "m4-offline-test"), function(ok, err, text, meta)
      if not ok or (meta and meta.done) then result = { ok = ok, error = err, text = text } end
    end)
    test.not_nil(result)
    return result
  end

  with_mock_request(function()
    for _, status in ipairs({ 401, 403, 429, 500 }) do
      http.request = function(_, _, options)
        options.on_header({ status = status })
        options.on_chunk('{"error":{"message":"fixture HTTP error"}}')
        options.on_done(true, nil, nil, { status = status })
      end
      local result = request_result()
      test.not_ok(result.ok)
      test.contains(result.error, "HTTP " .. status)
    end

    http.request = function(_, _, options)
      options.on_header({ status = 200 })
      options.on_chunk("data: {\"type\":\"response.output_text.delta\",\"delta\":\"")
      options.on_done(true, nil, nil, { status = 200 })
    end
    local result = request_result()
    test.not_ok(result.ok)
    test.contains(result.error, "incomplete JSON event")

    http.request = function(_, _, options)
      options.on_header({ status = 200 })
      options.on_chunk(sse({ type = "response.output_text.delta", delta = "unfinished" }))
      options.on_done(true, nil, nil, { status = 200 })
    end
    result = request_result()
    test.not_ok(result.ok)
    test.contains(result.error, "before a terminal response event")

    http.request = function(_, _, options)
      options.on_header({ status = 200 })
      options.on_done(false, "fixture connection closed", nil, { status = 200 })
    end
    result = request_result()
    test.not_ok(result.ok)
    test.contains(result.error, "fixture connection closed")

    http.request = function(_, _, options)
      options.on_header({ status = 200 })
      local chunk = sse({ type = "response.output_text.delta", delta = "한글 복구" })
      local split = assert(chunk:find("한", 1, true))
      options.on_chunk(chunk:sub(1, split))
      options.on_chunk(chunk:sub(split + 1) .. sse({ type = "response.completed", response = { status = "completed" } }))
      options.on_done(true, nil, nil, { status = 200 })
    end
    result = request_result()
    test.ok(result.ok)
    test.equal(result.text, "한글 복구")
  end)
end)
