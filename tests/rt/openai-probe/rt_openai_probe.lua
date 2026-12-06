-- mod-version: 3.16 -- priority: 110
-- SPDX-License-Identifier: MIT
-- Installed only in the network-enabled device test package.
local assistant = require "plugins.assistant"
local command = require "core.command"
local config = require "core.config"
local core = require "core"

local openai = assert(assistant.get_agent("openai"))
local endpoint = "https://api.openai.com"
local session_key

assistant.register_agent("openai", function()
  local agent = openai()
  local configure = agent.configure
  function agent:configure(settings)
    configure(self, settings)
    self.base_url = endpoint
    self.capabilities.tool_calling = false
    return self
  end
  function agent:get_api_key()
    if self.base_url == endpoint then return session_key end
  end
  function agent:configured_reasoning_effort()
    -- The chat probe lets the service choose defaults, including on GPT-4.1.
    return nil
  end
  return agent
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
    end
    dialog:show()
  end,
  ["rt-openai:clear-session-key"] = function()
    session_key = nil
    core.log("OpenAI session key cleared.")
  end,
})
