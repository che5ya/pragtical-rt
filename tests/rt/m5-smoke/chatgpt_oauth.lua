-- SPDX-License-Identifier: MIT
local http = require "core.http"
local json = require "core.json"
local login = require "core.chatgpt_login"
local loopback = require "core.oauth_loopback"
local oauth = require "core.chatgpt_oauth"
local test = require "core.test"

local start = 1800000000
local host_id = "urn:uuid:11111111-2222-4333-8444-555555555555"
local keys = { keys = { { kty = "RSA", kid = "fixture", n = "bg", e = "ZQ" } } }

local function fake_crypto()
  local sequence = 64
  return {
    random = function(size)
      sequence = sequence + 1
      return string.rep(string.char(sequence), size)
    end,
    sha256 = function() return string.rep("\0", 32) end,
    verify_rs256 = function(_, signature, modulus, exponent)
      return signature == "s" and modulus == "n" and exponent == "e"
    end,
  }
end

local function encoded(value)
  local alphabet = "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-_"
  local parts = {}
  for i = 1, #value, 3 do
    local a, b, c = value:byte(i, i + 2)
    local digits = { math.floor(a / 4), (a % 4) * 16 + math.floor((b or 0) / 16),
      ((b or 0) % 16) * 4 + math.floor((c or 0) / 64), (c or 0) % 64 }
    for j = 1, (c and 4 or b and 3 or 2) do
      parts[#parts + 1] = alphabet:sub(digits[j] + 1, digits[j] + 1)
    end
  end
  return table.concat(parts)
end

local function token(nonce, extra_claims, algorithm)
  local claims = {
    iss = oauth.issuer, aud = "oaiapp_fixture", sub = "subject",
    nonce = nonce, iat = start - 1, exp = start + 1800, email = "fixture@example.invalid",
  }
  for key, value in pairs(extra_claims or {}) do claims[key] = value end
  return encoded(json.encode({ alg = algorithm or "RS256", kid = "fixture" }))
    .. "." .. encoded(json.encode(claims)) .. ".cw"
end

local function fresh()
  return assert(oauth.begin(fake_crypto(), host_id, 1455))
end

test.test("A new host uses a stable opaque UUID format", function()
  local id = assert(oauth.new_host_id(fake_crypto()))
  test.equal(id, "urn:uuid:41414141-4141-4141-8141-414141414141")
end)

test.test("Dynamic registration generates fresh values and uses the issued client for exchange", function()
  local attempt, authorize = oauth.begin(fake_crypto(), host_id, 1455)
  test.contains(authorize, "client_id=dynamic_agent_client")
  test.contains(authorize, "agent_name_hint=Pragtical%20RT")
  test.contains(authorize, "redirect_uri=http%3A%2F%2F127.0.0.1%3A1455%2Fauth%2Fcallback")
  test.contains(authorize, "code_challenge_method=S256")
  test.not_equal(attempt.state, attempt.nonce)
  test.not_equal(attempt.verifier, attempt.nonce)
  local form = assert(oauth.callback(attempt, "state=" .. attempt.state .. "&code=a%2Bb&client_id=oaiapp_fixture"))
  test.equal(form.code, "a+b")
  test.equal(form.client_id, "oaiapp_fixture")
  test.equal(form.redirect_uri, attempt.redirect_uri)
  test.equal(form.resource, oauth.resource)
  test.equal(#form.code_verifier, 43)
  test.is_nil(oauth.callback(attempt, "state=" .. attempt.state .. "&code=b&client_id=oaiapp_fixture"))
end)

test.test("Invalid, duplicated or mismatching callback parameters cannot start an exchange", function()
  local attempt = fresh()
  local query = "state=" .. attempt.state
  test.is_nil(oauth.callback(attempt, query .. "&st%61te=" .. attempt.state .. "&code=x&client_id=oaiapp_fixture"))
  test.is_nil(oauth.callback(attempt, "state=different&code=x&client_id=oaiapp_fixture"))
  test.is_nil(oauth.callback(attempt, query .. "&code=%zz&client_id=oaiapp_fixture"))
  test.not_ok(attempt.used)
  local form, err = oauth.callback(attempt, query .. "&error=access_denied")
  test.is_nil(form)
  test.equal(err, "Access denied")
  test.ok(attempt.used)
end)

test.test("Returning authorization stays bound to the saved registration", function()
  local account = { client_id = "oaiapp_fixture", subject = "subject" }
  local attempt, url = oauth.begin(fake_crypto(), host_id, 49152, account)
  test.not_ok(url:find("agent_name_hint", 1, true))
  test.is_nil(oauth.callback(attempt, "state=" .. attempt.state .. "&code=x&client_id=other_client"))
  attempt = assert(oauth.begin(fake_crypto(), host_id, 49152, account))
  local form = assert(oauth.callback(attempt, "state=" .. attempt.state .. "&code=x"))
  test.equal(form.client_id, account.client_id)
  test.equal(form.redirect_uri, "http://127.0.0.1:49152/auth/callback")
end)

test.test("OpenAI ID tokens require a verified key and matching identity claims", function()
  local crypto = fake_crypto()
  local attempt = { nonce = "fixture-nonce", client_id = "oaiapp_fixture", subject = "subject" }
  local valid = token(attempt.nonce)
  test.equal(assert(oauth.verify_identity(crypto, valid, keys, attempt, start)).sub, "subject")
  test.is_nil(oauth.verify_identity(crypto, valid:sub(1, -3) .. "ZA", keys, attempt, start))
  test.is_nil(oauth.verify_identity(crypto, token(attempt.nonce, {}, "none"), keys, attempt, start))
  test.is_nil(oauth.verify_identity(crypto, valid, { keys = {} }, attempt, start))
  for _, claims in ipairs({
    { iss = "https://wrong.invalid" }, { sub = "another-subject" }, { aud = "another-client" },
    { aud = { "oaiapp_fixture", "another-client" } }, { exp = start }, { iat = start + 60 },
    { nbf = start + 60 }, { nonce = "another-attempt" },
  }) do
    test.is_nil(oauth.verify_identity(crypto, token(attempt.nonce, claims), keys, attempt, start))
  end
end)

test.test("Consent determines plan permission and HTTP inference uses the documented fields", function()
  local response = { access_token = "fixture", token_type = "Bearer", expires_in = 3600, scope = "openid email" }
  test.not_ok(assert(oauth.token_values(response, start)).plan_enabled)
  response.scope = "openid offline_access resource.invoke chatgpt.tokens.use.direct"
  test.is_nil(oauth.token_values(response, start))
  response.refresh_token = "replacement"
  local values = assert(oauth.token_values(response, start))
  test.ok(values.plan_enabled)
  test.equal(values.expires_at, start + 3600)
  test.equal(assert(oauth.refresh_form({ client_id = "oaiapp_fixture", refresh_token = values.refresh_token })).refresh_token,
    "replacement")
  test.same(oauth.inference_payload("available-model", { { role = "user", content = "hello" } }), {
    model = "available-model", input = { { role = "user", content = "hello" } }, store = false, stream = true,
  })
end)

test.test("Token exchange disables redirects and verifies the ID token before returning credentials", function()
  local crypto = fake_crypto()
  local attempt = fresh()
  local form = assert(oauth.callback(attempt, "state=" .. attempt.state .. "&code=fixture&client_id=oaiapp_fixture"))
  local original_post, original_get = http.post, http.get
  local result
  http.post = function(url, encoding, posted, options)
    test.equal(url, oauth.token_endpoint)
    test.equal(encoding, "application/x-www-form-urlencoded")
    test.same(posted, form)
    test.equal(options.follow_redirects, false)
    options.on_done(true, nil, json.encode({
      access_token = "fixture-access", token_type = "Bearer", expires_in = 3600,
      scope = "openid resource.invoke chatgpt.tokens.use.direct", id_token = token(attempt.nonce, {
        iat = os.time() - 1, exp = os.time() + 60,
      }),
    }), { status = 200 })
  end
  http.get = function(url, _, options)
    test.equal(url, oauth.jwks_endpoint)
    test.equal(options.follow_redirects, false)
    options.on_done(true, nil, json.encode(keys), { status = 200 })
  end
  local ok, err = pcall(login.exchange, crypto, attempt, form, host_id, function() return false end, function(record, problem)
    assert(record, problem)
    result = record
  end)
  http.post, http.get = original_post, original_get
  assert(ok, err)
  test.equal(result.subject, "subject")
  test.equal(result.client_id, "oaiapp_fixture")
  test.ok(result.plan_enabled)
end)

test.test("Loopback delivers one callback and closes its listening socket", function()
  local listener = assert(loopback.listen(oauth.callback_path, 5))
  local original = listener.server
  local port = listener.port
  local response
  http.get("http://127.0.0.1:" .. port .. oauth.callback_path .. "?state=synthetic", nil, {
    on_done = function(_, _, _, info) response = info and info.status end,
  })
  local deadline = system.get_time() + 5
  local result
  while system.get_time() < deadline and (not result or not response) do
    if not result then
      local value, err = listener:poll(function(query)
        test.equal(query, "state=synthetic")
        return "accepted", nil, true
      end)
      assert(not err, err)
      result = value
    end
    coroutine.yield(0.01)
  end
  listener:close()
  test.equal(result, "accepted")
  test.equal(response, 200)
  original:close()
  local client, err = original:accept()
  test.is_nil(client)
  test.equal(err, "server closed")
end)
