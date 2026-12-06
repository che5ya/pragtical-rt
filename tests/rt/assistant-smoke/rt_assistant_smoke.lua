-- mod-version: 3.16 -- priority: 110
-- SPDX-License-Identifier: MIT
-- This provider is installed only in the offline M3 device test package.
local assistant = require "plugins.assistant"
local Agent = require "plugins.assistant.agent"
local Backend = require "plugins.assistant.backend"
local config = require "core.config"

local id = "rt-offline-smoke"
local SmokeBackend = Backend:extend()

function SmokeBackend:ready()
  return true
end

function SmokeBackend:send(_, _, callback)
  callback(true, nil, "RT offline Assistant fixture passed.", { done = true })
end

assistant.register_backend(id, SmokeBackend)
assistant.register_agent(id, function()
  return Agent({
    name = id,
    display_name = "RT Offline Smoke",
    backend = id,
    model = "fixture",
    stream = false,
  })
end)

local settings = config.plugins.assistant
settings.agent = id
settings.backend = id
settings.auto_save = true
settings.auto_compact = false
settings.generate_conversation_titles = false
settings.fetch_model_metadata = false
settings.log_raw_messages = false
settings.web_search_tools = false
settings.mcp.enabled = false
