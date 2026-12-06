-- SPDX-License-Identifier: MIT
local http = require "core.http"
local test = require "core.test"

local function request(address, path, headers)
  local result
  http.get(assert(os.getenv(address)) .. path, nil, {
    timeout = 5,
    headers = headers,
    on_done = function(ok, err, data, info)
      result = { ok = ok, err = err, data = data, info = info }
    end,
  })
  local deadline = system.get_time() + 6
  while not result and system.get_time() < deadline do coroutine.yield(0.01) end
  test.not_nil(result, "TLS test request did not complete")
  return result
end

test.test("TLS accepts a trusted certificate for the requested IP", function()
  local result = request("RT_TLS_TRUSTED", "/ok")
  test.ok(result.ok, result.err)
  test.equal(result.info.status, 200)
  test.equal(result.data, "trusted TLS")
end)

test.test("TLS rejects a trusted certificate for a different host", function()
  local result = request("RT_TLS_WRONG_HOST", "/ok")
  test.not_ok(result.ok, "wrong-host certificate was accepted")
  test.ok(result.err:lower():find("verif", 1, true), result.err)
end)

test.test("TLS rejects an untrusted certificate", function()
  local result = request("RT_TLS_UNTRUSTED", "/ok")
  test.not_ok(result.ok, "untrusted certificate was accepted")
  test.ok(result.err:lower():find("verif", 1, true), result.err)
end)

test.test("HTTP follows a same-origin redirect with credentials", function()
  local result = request("RT_TLS_TRUSTED", "/same-origin", { Authorization = "Bearer test-fixture" })
  test.ok(result.ok, result.err)
  test.equal(result.data, "trusted TLS")
end)

test.test("HTTP refuses cross-origin redirects carrying credentials", function()
  local result = request("RT_TLS_TRUSTED", "/other-origin", { aUtHoRiZaTiOn = "Bearer test-fixture" })
  test.not_ok(result.ok)
  test.equal(result.err, "refusing cross-origin redirect with credentials")
end)

test.test("HTTP refuses HTTPS downgrade redirects", function()
  local result = request("RT_TLS_TRUSTED", "/downgrade")
  test.not_ok(result.ok)
  test.equal(result.err, "refusing HTTPS downgrade redirect")
end)
