-- SPDX-License-Identifier: MIT
-- OpenAI's public OAuth contract for locally hosted open-source apps.
local json = require "core.json"

local oauth = {
  issuer = "https://auth.openai.com",
  resource = "https://api.openai.com/v1",
  callback_path = "/auth/callback",
  requested_scopes = "openid profile email offline_access resource.invoke chatgpt.tokens.use.direct",
}
oauth.authorize_endpoint = oauth.issuer .. "/api/accounts/authorize"
oauth.token_endpoint = oauth.issuer .. "/api/accounts/oauth/token"
oauth.jwks_endpoint = oauth.issuer .. "/.well-known/jwks.json"
oauth.discovery_endpoint = oauth.issuer .. "/.well-known/openid-configuration"
oauth.initial_client = "dynamic_agent_client"

local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
local alphabet_values = {}
for index = 1, #alphabet do alphabet_values[alphabet:byte(index)] = index - 1 end

local function base64url(data)
  local result, bits, accumulator = {}, 0, 0
  for index = 1, #data do
    accumulator, bits = accumulator * 256 + data:byte(index), bits + 8
    while bits >= 6 do
      bits = bits - 6
      local digit = math.floor(accumulator / 2 ^ bits)
      result[#result + 1] = alphabet:sub(digit + 1, digit + 1)
      accumulator = accumulator % 2 ^ bits
    end
  end
  if bits > 0 then
    local digit = accumulator * 2 ^ (6 - bits)
    result[#result + 1] = alphabet:sub(digit + 1, digit + 1)
  end
  return table.concat(result)
end

local function from_base64url(encoded)
  if type(encoded) ~= "string" or encoded == "" or #encoded % 4 == 1 then return nil end
  local result, bits, accumulator = {}, 0, 0
  for index = 1, #encoded do
    local digit = alphabet_values[encoded:byte(index)]
    if not digit then return nil end
    accumulator, bits = accumulator * 64 + digit, bits + 6
    if bits >= 8 then
      bits = bits - 8
      result[#result + 1] = string.char(math.floor(accumulator / 2 ^ bits))
      accumulator = accumulator % 2 ^ bits
    end
  end
  if accumulator ~= 0 then return nil end
  return table.concat(result)
end

local function encode_query(params)
  local values = {}
  for key, value in pairs(params) do
    values[#values + 1] = key .. "=" .. value:gsub("([^%w%._~%-])", function(byte)
      return string.format("%%%02X", byte:byte())
    end)
  end
  table.sort(values)
  return table.concat(values, "&")
end

local function decode_component(data)
  data = data:gsub("+", " ")
  if data:gsub("%%%x%x", ""):find("%%") then return nil end
  return (data:gsub("%%(%x%x)", function(hex) return string.char(tonumber(hex, 16)) end))
end

local function parse_query(query)
  if type(query) ~= "string" or #query > 16384 then return nil end
  local entries = {}
  for entry in query:gmatch("[^&]+") do
    local raw_key, raw_value = entry:match("^([^=]+)=(.*)$")
    if not raw_key then return nil end
    local key, value = decode_component(raw_key), decode_component(raw_value)
    if not key or not value or entries[key] ~= nil or key:find("[%c]") or value:find("[%c]") then
      return nil
    end
    entries[key] = value
  end
  return entries
end

local function same_secret(received, expected)
  if type(received) ~= "string" or type(expected) ~= "string" or #received ~= #expected then return false end
  local difference = 0
  for i = 1, #expected do difference = difference + math.abs(received:byte(i) - expected:byte(i)) end
  return difference == 0
end

local function issued_client(value)
  return type(value) == "string" and #value <= 256 and value ~= oauth.initial_client
    and value:match("^[%w_.%-]+$") ~= nil
end

local function random_parameter(crypto)
  local bytes = crypto.random(32)
  if type(bytes) ~= "string" or #bytes ~= 32 then return nil end
  return base64url(bytes)
end

function oauth.new_host_id(crypto)
  local bytes = crypto.random(16)
  if type(bytes) ~= "string" or #bytes ~= 16 then return nil, "Secure random generation failed" end
  local hex = {}
  for i = 1, 16 do
    local byte = bytes:byte(i)
    if i == 7 then byte = 64 + byte % 16 end
    if i == 9 then byte = 128 + byte % 64 end
    hex[i] = ("%02x"):format(byte)
  end
  return "urn:uuid:" .. table.concat(hex, "", 1, 4) .. "-" .. table.concat(hex, "", 5, 6)
    .. "-" .. table.concat(hex, "", 7, 8) .. "-" .. table.concat(hex, "", 9, 10)
    .. "-" .. table.concat(hex, "", 11, 16)
end

function oauth.begin(crypto, host_id, port, account, request_consent)
  if type(host_id) ~= "string" or host_id == "" or type(port) ~= "number"
    or port % 1 ~= 0 or port < 1 or port > 65535 then
    return nil, "Invalid ChatGPT plan host or callback port"
  end
  if account and (not issued_client(account.client_id) or type(account.subject) ~= "string" or account.subject == "") then
    return nil, "Invalid saved ChatGPT account"
  end
  local state, nonce, verifier = random_parameter(crypto), random_parameter(crypto), random_parameter(crypto)
  if not state or not nonce or not verifier then return nil, "Secure random generation failed" end
  local digest = crypto.sha256(verifier)
  if type(digest) ~= "string" or #digest ~= 32 then return nil, "PKCE SHA-256 failed" end

  local attempt = {
    state = state,
    nonce = nonce,
    verifier = verifier,
    redirect_uri = "http://127.0.0.1:" .. port .. oauth.callback_path,
    client_id = account and account.client_id,
    subject = account and account.subject,
  }
  local args = {
    client_id = attempt.client_id or oauth.initial_client,
    agent_name_hint = not account and "Pragtical RT" or nil,
    ext_agent_host_id = host_id,
    response_type = "code",
    redirect_uri = attempt.redirect_uri,
    scope = oauth.requested_scopes,
    resource = oauth.resource,
    state = state,
    nonce = nonce,
    code_challenge_method = "S256",
    code_challenge = base64url(digest),
    prompt = account and request_consent and "consent" or nil,
  }
  return attempt, oauth.authorize_endpoint .. "?" .. encode_query(args)
end

function oauth.callback(attempt, query)
  if attempt.used then return nil, "Authorization attempt has already finished" end
  local params = parse_query(query)
  if not params or not same_secret(params.state, attempt.state) then
    return nil, "Invalid authorization callback"
  end
  attempt.used = true
  if params.error then return nil, params.error == "access_denied" and "Access denied" or "Authorization failed" end
  local client = attempt.client_id or params.client_id
  if not issued_client(client) or (params.client_id and params.client_id ~= client)
    or not params.code or params.code == "" then
    return nil, "Incomplete registration or mismatched client ID"
  end
  attempt.client_id = client
  local form = {
    grant_type = "authorization_code",
    client_id = client,
    code = params.code,
    code_verifier = attempt.verifier,
    redirect_uri = attempt.redirect_uri,
    resource = oauth.resource,
  }
  attempt.verifier = nil
  return form
end

function oauth.refresh_form(account)
  if not issued_client(account.client_id) or type(account.refresh_token) ~= "string" or account.refresh_token == "" then
    return nil, "No renewable ChatGPT session"
  end
  return {
    grant_type = "refresh_token",
    client_id = account.client_id,
    refresh_token = account.refresh_token,
    resource = oauth.resource,
  }
end

local function json_table(text)
  if type(text) ~= "string" then return nil end
  local ok, data = pcall(json.decode, text)
  if ok and type(data) == "table" then return data end
end

local function audience_matches(claims, client)
  if claims.azp ~= nil and claims.azp ~= client then return false end
  if type(claims.aud) == "string" then return claims.aud == client end
  if type(claims.aud) ~= "table" or (#claims.aud > 1 and claims.azp ~= client) then return false end
  for _, value in ipairs(claims.aud) do
    if value == client then return true end
  end
  return false
end

local function find_rsa_key(jwks, kid)
  if type(jwks) ~= "table" or type(jwks.keys) ~= "table" then return nil end
  local selected
  for _, key in ipairs(jwks.keys) do
    if type(key) == "table" and key.kid == kid then
      if selected then return nil end
      selected = key
    end
  end
  if not selected or selected.kty ~= "RSA" or (selected.use and selected.use ~= "sig")
    or (selected.alg and selected.alg ~= "RS256") then return nil end
  return from_base64url(selected.n), from_base64url(selected.e)
end

function oauth.verify_identity(crypto, token, jwks, attempt, now)
  if type(token) ~= "string" or #token > 65536 or not issued_client(attempt.client_id) then
    return nil, "Invalid ChatGPT ID token"
  end
  local header64, claims64, signature64 = token:match("^([^.]+)%.([^.]+)%.([^.]+)$")
  local header = json_table(from_base64url(header64))
  if not header or header.alg ~= "RS256" or type(header.kid) ~= "string" or header.kid == ""
    or header.crit ~= nil then return nil, "Unsupported ChatGPT ID token header" end
  local modulus, exponent = find_rsa_key(jwks, header.kid)
  local signature = from_base64url(signature64)
  if not modulus or not exponent or not signature
    or not crypto.verify_rs256(header64 .. "." .. claims64, signature, modulus, exponent) then
    return nil, "ChatGPT ID token signature rejected"
  end
  local claims = json_table(from_base64url(claims64))
  if not claims or claims.iss ~= oauth.issuer or not audience_matches(claims, attempt.client_id)
    or type(claims.exp) ~= "number" or claims.exp <= now
    or type(claims.iat) ~= "number" or claims.iat > now + 5
    or (claims.nbf ~= nil and (type(claims.nbf) ~= "number" or claims.nbf > now + 5))
    or not same_secret(claims.nonce, attempt.nonce)
    or type(claims.sub) ~= "string" or claims.sub == ""
    or (attempt.subject and claims.sub ~= attempt.subject) then
    return nil, "ChatGPT ID token claims rejected"
  end
  return claims
end

function oauth.token_values(response, now)
  if type(response) ~= "table" or type(response.scope) ~= "string"
    or type(response.access_token) ~= "string" or response.access_token == ""
    or type(response.token_type) ~= "string" or response.token_type:lower() ~= "bearer"
    or type(response.expires_in) ~= "number" or response.expires_in <= 0
    or response.expires_in == math.huge then
    return nil, "Invalid ChatGPT token response"
  end
  local scopes = {}
  for scope in response.scope:gmatch("%S+") do scopes[scope] = true end
  if scopes.offline_access and (type(response.refresh_token) ~= "string" or response.refresh_token == "") then
    return nil, "ChatGPT did not return a refresh token"
  end
  return {
    access_token = response.access_token,
    refresh_token = scopes.offline_access and response.refresh_token or nil,
    expires_at = now + response.expires_in,
    earliest_refresh_at = type(response.earliest_refresh_at) == "number" and response.earliest_refresh_at or nil,
    scopes = scopes,
    plan_enabled = scopes["chatgpt.tokens.use.direct"] == true and scopes["resource.invoke"] == true,
  }
end

-- Only read-only text inference is enabled for the first ChatGPT plan build.
function oauth.inference_payload(model, input, instructions)
  return { model = model, input = input, instructions = instructions, store = false, stream = true }
end

return oauth
