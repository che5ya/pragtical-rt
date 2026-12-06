-- SPDX-License-Identifier: MIT
local core = require "core"
local http = require "core.http"
local json = require "core.json"
local oauth = require "core.chatgpt_oauth"
local loopback = require "core.oauth_loopback"

local login = {}

local function request(endpoint, form, cancelled, callback, expect_json)
  local options = {
    follow_redirects = false,
    decode_json = false,
    timeout = 20,
    is_cancelled = cancelled,
    on_done = function(ok, _, body, info)
      if cancelled and cancelled() then return end
      local status = info and info.status
      if not ok or status ~= 200 then
        local valid, data = pcall(json.decode, body or "")
        local code = valid and type(data) == "table" and data.error
        code = type(code) == "string" and code:match("^[%w_]+$") and code:sub(1, 80) or nil
        callback(nil, status and ("OpenAI HTTP " .. status) or "OpenAI connection failed", code, status)
        return
      end
      if not expect_json then callback(true); return end
      local decoded, data = pcall(json.decode, body or "")
      if decoded and type(data) == "table" then callback(data)
      else callback(nil, "Invalid OpenAI response") end
    end,
  }
  if form then http.post(endpoint, "application/x-www-form-urlencoded", form, options)
  else http.get(endpoint, nil, options) end
end

function login.exchange(crypto, attempt, form, host_id, cancelled, callback)
  request(oauth.token_endpoint, form, cancelled, function(response, err, code)
    if not response then callback(nil, err, code); return end
    local tokens, token_error = oauth.token_values(response, os.time())
    if not tokens then callback(nil, token_error); return end
    request(oauth.jwks_endpoint, nil, cancelled, function(jwks, key_error)
      if not jwks then callback(nil, key_error); return end
      local identity, identity_error = oauth.verify_identity(crypto, response.id_token, jwks, attempt, os.time())
      if not identity then callback(nil, identity_error); return end
      tokens.client_id, tokens.subject = attempt.client_id, identity.sub
      tokens.email = type(identity.email) == "string" and identity.email:gsub("[%c]", "") or nil
      tokens.host_id, tokens.id_token = host_id, response.id_token
      callback(tokens)
    end, true)
  end, true)
end

---Open the system browser only after binding the local callback. Returns a
---cancellation function. The callback receives a verified registration.
function login.start(crypto, host_id, account, callback, request_consent)
  local listener, err = loopback.listen(oauth.callback_path, 180)
  if not listener then return nil, err end
  local attempt, url = oauth.begin(crypto, host_id, listener.port, account, request_consent)
  if not attempt then listener:close(); return nil, url end
  local opened = system.open_url(url)
  if not opened then listener:close(); return nil, "Could not open the system browser" end

  local finished = false
  local function is_finished() return finished end
  local function complete(account_result, problem, code)
    if finished then return end
    finished = true
    listener:close()
    callback(account_result, problem, code)
  end
  core.add_thread(function()
    while not finished do
      local form, problem = listener:poll(function(query)
        local result, callback_error = oauth.callback(attempt, query)
        return result, callback_error, attempt.used
      end)
      if form then login.exchange(crypto, attempt, form, host_id, is_finished, complete); return end
      if problem then complete(nil, problem); return end
      coroutine.yield(0.025)
    end
  end)
  return function() complete(nil, "ChatGPT sign-in cancelled") end
end

function login.refresh(account, callback)
  local form, err = oauth.refresh_form(account)
  if not form then callback(nil, err); return end
  request(oauth.token_endpoint, form, nil, function(response, problem, code)
    if not response then callback(nil, problem, code); return end
    local tokens, token_error = oauth.token_values(response, os.time())
    if not tokens then callback(nil, token_error); return end
    tokens.client_id, tokens.subject, tokens.email = account.client_id, account.subject, account.email
    tokens.host_id, tokens.id_token, tokens.model = account.host_id, account.id_token, account.model
    callback(tokens)
  end, true)
end

function login.revoke(account, callback)
  if type(account.refresh_token) ~= "string" or account.refresh_token == "" then callback(true); return end
  local function send_with_backoff(endpoint, form, expect_json, retries, next_step)
    request(endpoint, form, nil, function(result, err, _, status)
      if not result and retries < 2 and (not status or status >= 500) then
        core.add_thread(function()
          coroutine.yield(2 ^ retries)
          send_with_backoff(endpoint, form, expect_json, retries + 1, next_step)
        end)
      else
        next_step(result, err)
      end
    end, expect_json)
  end
  send_with_backoff(oauth.discovery_endpoint, nil, true, 0, function(discovery, err)
    if not discovery then callback(nil, err); return end
    local endpoint = discovery.revocation_endpoint
    if discovery.issuer ~= oauth.issuer or type(endpoint) ~= "string"
      or not endpoint:match("^https://auth%.openai%.com/[%w_/%-%.]+$") then
      callback(nil, "Invalid OpenAI revocation endpoint")
      return
    end
    send_with_backoff(endpoint, {
      client_id = account.client_id,
      token = account.refresh_token,
      token_type_hint = "refresh_token",
    }, false, 0, callback)
  end)
end

return login
