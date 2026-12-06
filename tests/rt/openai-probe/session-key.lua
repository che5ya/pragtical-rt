-- SPDX-License-Identifier: MIT
local assistant = require "plugins.assistant"
local command = require "core.command"
local test = require "core.test"

test.test("OpenAI probe uses a masked session key only for the official origin", function()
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

  local agent = assistant.get_agent("openai")()
  test.is_nil(agent:get_headers().Authorization)
  dialog:on_save("sk-test-fixture")
  dialog:on_close()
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
