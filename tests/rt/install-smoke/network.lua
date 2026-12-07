-- SPDX-License-Identifier: MIT
local http = require "core.http"
local test = require "core.test"
local net = require "net"

local url = "https://raw.githubusercontent.com/pragtical/pragtical/v3.16.0/LICENSE"

test.test("Editor downloads a public file over verified HTTPS", function()
  test.type(net.get_cacert_path(), "string", "no readable CA bundle")
  local result
  http.get(url, nil, {
    timeout = 15,
    follow_redirects = false,
    on_done = function(ok, err, body, info)
      result = { ok = ok, err = err, body = body, status = info and info.status }
    end,
  })
  local deadline = system.get_time() + 17
  while not result and system.get_time() < deadline do coroutine.yield(0.02) end
  test.not_nil(result, "HTTPS request did not complete")
  test.ok(result.ok, result.err)
  test.equal(result.status, 200)
  test.contains(result.body, "Copyright (c) 2023 Pragtical Team")
end)
