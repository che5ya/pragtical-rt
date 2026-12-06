-- SPDX-License-Identifier: MIT
local core = require "core"
local test = require "core.test"
local assistant = require "plugins.assistant"
local Conversation = require "plugins.assistant.conversation"

local agent_id = "rt-offline-smoke"
local prompt = "Surface RT session smoke"
local reply = "RT offline Assistant fixture passed."

local function send_and_save()
  test.is_nil(rawget(_G, "net"), "this test requires the offline build")
  local root = core.root_project().path
  local view = assert(assistant.start_conversation(agent_id))
  test.equal(view.agent.name, agent_id)
  view.prompt_doc:insert(1, 1, prompt)
  view:submit()

  local end_time = system.get_time() + 5
  repeat
    local saved = Conversation.load(view.conversation.id, root)
    if saved then
      for _, message in ipairs(saved.messages) do
        if message.role == "assistant" and message.message == reply then return end
      end
    end
    coroutine.yield(0.01)
  until system.get_time() >= end_time
  test.fail("Assistant reply was not saved in the open project")
end

if os.getenv("PRAGTICAL_RT_SMOKE_RESUME_ONLY") ~= "1" then
  test.test("offline Assistant panel sends and persists a local conversation", send_and_save)
end

test.test("saved offline Assistant conversation reopens in the same project", function()
  local root = core.root_project().path
  for _, item in ipairs(Conversation.list(root)) do
    local session = Conversation.load(item.id, root)
    if session and session.agent == agent_id then
      local has_prompt, has_reply = false, false
      for _, message in ipairs(session.messages) do
        has_prompt = has_prompt or (message.role == "user" and message.message:find(prompt, 1, true) ~= nil)
        has_reply = has_reply or (message.role == "assistant" and message.message == reply)
      end
      if has_prompt and has_reply then
        local resumed = assert(assistant.resume_conversation(item.id, root))
        test.equal(resumed.conversation.id, item.id)
        return
      end
    end
  end
  test.fail("No saved offline Assistant conversation found in this project")
end)
