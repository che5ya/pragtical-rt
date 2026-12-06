-- SPDX-License-Identifier: MIT
-- Unauthenticated read-only probe: never read an API key or send a prompt.
local http = require "core.http"
local test = require "core.test"
local net = require "net"

test.test("OpenAI HTTPS is reachable with certificate and hostname verification", function()
  test.type(net.get_cacert_path(), "string", "no readable CA bundle")
  local result
  http.get("https://api.openai.com/v1/models", nil, {
    timeout = 15,
    on_done = function(ok, err, _, info)
      result = { ok = ok, err = err, status = info and info.status }
    end,
  })
  local deadline = system.get_time() + 17
  while not result and system.get_time() < deadline do coroutine.yield(0.02) end
  test.not_nil(result, "OpenAI HTTPS request did not complete")
  test.ok(result.ok, result.err)
  test.equal(result.status, 401, "expected unauthenticated OpenAI response after TLS")
end)
