-- mod-version: 3.16 -- priority: 120
-- SPDX-License-Identifier: MIT
-- Shared by the RT release and the M5 device validation package.
local release_profile = (...) == "plugins.rt_chatgpt"
local assistant = require "plugins.assistant"
local OpenAI = require "plugins.assistant.agent.openai"
local Backend = require "plugins.assistant.backend"
local core = require "core"
local command = require "core.command"
local http = require "core.http"
local json = require "core.json"
local oauth = require "core.chatgpt_oauth"
local login = require "core.chatgpt_login"
local accounts = require "core.chatgpt_accounts"
local dpapi = require "dpapi"
local crypto = require "auth_crypto"

local provider = "chatgpt_plan"
local store, cancel_signin, busy
local terminal_refresh_errors = {
  invalid_grant = true, token_expired = true, refresh_token_expired = true,
  refresh_token_invalidated = true, refresh_token_reused = true,
}

local function report(status)
  if release_profile or os.getenv("PRAGTICAL_RT_M5_VALIDATION") ~= "1" then return end
  local file = io.open(EXEDIR .. PATHSEP .. "m5-validation.txt", "ab")
  if file then
    file:write(status .. "\r\n")
    file:close()
  end
end

local function open_store()
  if store then return store end
  local err
  store, err = accounts.open(dpapi, crypto, USERDIR)
  return store, err
end

local function account_label(account)
  return (account.email or "ChatGPT account") .. " (" .. account.client_id:sub(-8) .. ")"
end

local function with_token(client_id, callback)
  local profiles, err = open_store()
  if not profiles then callback(nil, err); return end
  local current = profiles:active()
  if busy then callback(nil, "Another ChatGPT account operation is in progress"); return end
  if not current or current.client_id ~= client_id or not current.plan_enabled or not current.access_token then
    callback(nil, "Select an authorized account with Continue with ChatGPT")
  elseif current.expires_at > os.time() + 30
    or (current.expires_at > os.time() and current.earliest_refresh_at
      and current.earliest_refresh_at > os.time()) then
    callback(current.access_token)
  else
    busy = true
    login.refresh(current, function(next_account, problem, code)
      busy = false
      if not next_account then
        report("LIVE CHATGPT REFRESH FAILED")
        if terminal_refresh_errors[code] then
          local saved, save_error = profiles:sign_out(current.client_id)
          if not saved then callback(nil, save_error); return end
          callback(nil, "ChatGPT session expired. Sign in again.")
        else
          callback(nil, problem)
        end
        return
      end
      local ok, save_error = profiles:activate(next_account)
      if not ok then callback(nil, save_error)
      elseif not next_account.plan_enabled then callback(nil, "ChatGPT plan permission is missing")
      else
        report("LIVE CHATGPT REFRESH PASS")
        callback(next_account.access_token)
      end
    end)
  end
end

local function model_choices(token, callback)
  http.get(oauth.resource .. "/models", nil, {
    headers = { Authorization = "Bearer " .. token },
    follow_redirects = false,
    timeout = 20,
    on_done = function(ok, _, result, info)
      local status = info and info.status
      if not ok or status ~= 200 or type(result) ~= "table" or type(result.models) ~= "table" then
        callback(nil, status and ("ChatGPT model list HTTP " .. status) or "ChatGPT model list unavailable")
        return
      end
      local choices = {}
      for _, model in ipairs(result.models) do
        if type(model) == "table" and model.visibility == "list" and type(model.slug) == "string"
          and model.slug ~= "" then
          choices[#choices + 1] = { text = model.slug, info = model.display_name }
        end
      end
      if #choices == 0 then callback(nil, "No ChatGPT models are available"); return end
      callback(choices)
    end,
  })
end

local function select_model(account)
  with_token(account.client_id, function(token, err)
    if not token then core.error("%s", err); return end
    model_choices(token, function(choices, problem)
      if not choices then core.error("%s", problem); return end
      core.command_view:enter("ChatGPT plan model", {
        show_suggestions = true,
        suggest = function() return choices end,
        validate = function(_, item)
          return item ~= nil and store:active() and store:active().client_id == account.client_id
        end,
        submit = function(_, item)
          store:active().model = item.text
          local saved, save_error = store:save()
          if not saved then core.error("%s", save_error); return end
          assistant.start_conversation(provider)
        end,
      })
    end)
  end)
end

local function begin(account, request_consent)
  local profiles, err = open_store()
  if not profiles then core.error("%s", err); return end
  if busy then core.warn("A ChatGPT account operation is already in progress"); return end
  local cancel, problem = login.start(crypto, profiles.db.host_id, account, function(registration, failure)
    cancel_signin, busy = nil, false
    if not registration then report("LIVE CHATGPT SIGN-IN FAILED"); core.error("%s", failure); return end
    local ok, save_error = profiles:activate(registration)
    if not ok then core.error("%s", save_error); return end
    report("LIVE CHATGPT SIGN-IN VERIFIED")
    if not registration.plan_enabled then
      report("LIVE CHATGPT PLAN PERMISSION MISSING")
      core.warn("Signed in to ChatGPT. Plan usage permission was not granted.")
      return
    end
    report("LIVE CHATGPT PLAN PERMISSION GRANTED")
    select_model(registration)
  end, request_consent)
  if not cancel then report("LIVE CHATGPT BROWSER OR LISTENER FAILED"); core.error("%s", problem); return end
  cancel_signin, busy = cancel, true
  core.log("Continue with ChatGPT in the system browser.")
end

command.add(nil, {
  ["chatgpt-plan:continue-with-chatgpt"] = function()
    local profiles, err = open_store()
    if not profiles then core.error("%s", err); return end
    local choices = { { text = "Add ChatGPT account" } }
    for _, account in pairs(profiles.db.accounts) do
      local active = profiles.db.active == account.client_id and "Active registration" or "Saved registration"
      choices[#choices + 1] = { text = account_label(account), info = active, account = account }
    end
    if #choices == 1 then begin(); return end
    core.command_view:enter("Continue with ChatGPT", {
      show_suggestions = true,
      suggest = function() return choices end,
      validate = function(_, item) return item ~= nil end,
      submit = function(_, item) begin(item.account) end,
    })
  end,
  ["chatgpt-plan:new-conversation"] = function()
    local profiles, err = open_store()
    local account = profiles and profiles:active()
    if account then select_model(account)
    else core.error("%s", err or "Start with Continue with ChatGPT") end
  end,
  ["chatgpt-plan:enable-plan-usage"] = function()
    local profiles, err = open_store()
    local account = profiles and profiles:active()
    if not account then core.error("%s", err or "Start with Continue with ChatGPT")
    elseif not account.plan_enabled then begin(account, true)
    else core.log("ChatGPT plan permission is already enabled") end
  end,
  ["chatgpt-plan:cancel-sign-in"] = function()
    if cancel_signin then cancel_signin() end
  end,
  ["chatgpt-plan:sign-out"] = function()
    local profiles, err = open_store()
    local current = profiles and profiles:active()
    if not current then core.warn("%s", err or "There is no active ChatGPT account"); return end
    if busy then core.warn("A ChatGPT account operation is already in progress"); return end
    busy = true
    login.revoke(current, function(revoked)
      local ok, save_error = profiles:sign_out(current.client_id)
      busy = false
      if not ok then core.error("%s", save_error)
      elseif revoked then report("LIVE CHATGPT SIGN-OUT PASS"); core.log("Signed out of ChatGPT")
      else
        report("LIVE CHATGPT SIGN-OUT LOCAL ONLY")
        core.warn("Signed out locally. Remote revocation was not confirmed. Disconnect the app in ChatGPT Settings.")
      end
    end)
  end,
})

if release_profile then
  core.menu_view:register({ "tools", "assistant" }, {
    { id = "chatgpt-plan", text = "ChatGPT Plan", items = {
      { id = "sign-in", text = "Continue with ChatGPT...", command = "chatgpt-plan:continue-with-chatgpt" },
      { id = "new", text = "New Conversation...", command = "chatgpt-plan:new-conversation" },
      { id = "sign-out", text = "Sign Out", command = "chatgpt-plan:sign-out" },
    } },
  }, "rt-chatgpt-plan")
end

assistant.register_agent(provider, function()
  local account = store and store:active()
  local agent = OpenAI({
    name = provider,
    display_name = "OpenAI (ChatGPT plan)",
    backend = provider,
    model = account and account.model or "",
    api_key_env = "",
    capabilities = { tool_calling = false, vision = false, local_compact = false },
  })
  agent.chatgpt_registration = account and account.client_id
  function agent:build_payload(conversation)
    local base = OpenAI.build_payload(self, conversation)
    local text = {}
    for _, item in ipairs(base.input) do
      if (item.role == "user" or item.role == "assistant" or item.role == "developer")
        and type(item.content) == "string" then
        text[#text + 1] = { role = item.role, content = item.content }
      end
    end
    return oauth.inference_payload(self.model, text, base.instructions)
  end
  return agent
end)

assistant.register_backend(provider, function()
  local backend = Backend(provider)
  function backend:list_models(agent, callback)
    with_token(agent.chatgpt_registration, function(token, err)
      if not token then callback(false, err); return end
      model_choices(token, function(choices, problem)
        if not choices then callback(false, problem); return end
        local names = {}
        for _, item in ipairs(choices) do names[#names + 1] = item.text end
        callback(true, nil, names)
      end)
    end)
  end
  function backend:send(agent, conversation, callback)
    local request_id = self:begin_request()
    local epoch = self.cancel_epoch
    local registration = agent.chatgpt_registration
    local saved = conversation.options.chatgpt_registration
    local function finish(ok, err, text, info)
      if self.request_id ~= request_id then return end
      self:finish_request()
      agent:set_loading(false)
      conversation:set_status(ok and "idle" or "error", { autosave = false })
      callback(ok, err, text, { done = ok, info = info })
    end
    local function cancelled()
      local account = store and store:active()
      return self.request_id ~= request_id or self:is_cancelled(epoch) or busy
        or not account or account.client_id ~= registration
    end

    if not registration or (saved and saved ~= registration) or agent.model == "" then
      finish(false, "Choose the ChatGPT account and model for this conversation")
      return
    end
    conversation.options.chatgpt_registration = registration
    agent:set_loading(true)
    conversation:set_status("working", { autosave = false })
    with_token(registration, function(token, err)
      if not token then finish(false, err); return end
      if cancelled() then finish(false, "ChatGPT request cancelled"); return end
      local pieces, completed, stream_error = {}, false, false
      http.sse(oauth.resource .. "/responses", {
        method = "POST",
        submit_type = "application/json",
        params = agent:build_payload(conversation),
        headers = { Authorization = "Bearer " .. token },
        follow_redirects = false,
        timeout = 300,
        is_cancelled = cancelled,
        on_event = function(event, info)
          if not info or info.status ~= 200 or completed or stream_error or cancelled() then return end
          local decoded, data = pcall(json.decode, event.data)
          if not decoded or type(data) ~= "table" then stream_error = true; return end
          if data.type == "response.completed" then
            completed = type(data.response) == "table" and data.response.status == "completed"
          elseif data.type == "error" or data.type == "response.failed" or data.type == "response.incomplete" then
            stream_error = true
          elseif data.type == "response.output_text.delta" and type(data.delta) == "string" then
            pieces[#pieces + 1] = data.delta
            callback(true, nil, table.concat(pieces), { partial = true })
          end
        end,
        on_done = function(ok, _, info)
          local status = info and info.status
          if cancelled() then finish(false, "ChatGPT request cancelled", nil, info)
          elseif status and status ~= 200 then
            report("LIVE CHATGPT INFERENCE HTTP " .. status)
            finish(false, "ChatGPT plan request returned HTTP " .. status, nil, info)
          elseif not ok or not completed or stream_error then
            report("LIVE CHATGPT INFERENCE DID NOT COMPLETE")
            finish(false, "ChatGPT stream did not complete", nil, info)
          else
            report("LIVE CHATGPT INFERENCE PASS")
            finish(true, nil, table.concat(pieces), info)
          end
        end,
      })
    end)
  end
  return backend
end)
