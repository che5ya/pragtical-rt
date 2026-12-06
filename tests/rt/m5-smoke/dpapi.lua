-- SPDX-License-Identifier: MIT
local test = require "core.test"

if PLATFORM ~= "Windows" then
  test.test("DPAPI is exposed only on Windows", function()
    local loaded = pcall(require, "dpapi")
    test.not_ok(loaded)
  end)
  return
end

local dpapi = require "dpapi"
local purpose = "pragtical.m5.fixture"
local fixture = "synthetic\0credential\255"

test.test("DPAPI protects and restores binary data for the current user", function()
  local blob = assert(dpapi.protect(fixture, purpose))
  test.not_equal(blob, fixture)
  test.equal(dpapi.unprotect(blob, purpose), fixture)
end)

test.test("DPAPI rejects different purposes and truncated data", function()
  local blob = assert(dpapi.protect(fixture, purpose))
  local value, err = dpapi.unprotect(blob, purpose .. ".other")
  test.is_nil(value)
  test.match(err, "DPAPI unprotect failed", true)
  value, err = dpapi.unprotect(blob:sub(1, 10), purpose)
  test.is_nil(value)
  test.match(err, "DPAPI unprotect failed", true)
end)

test.test("DPAPI requires a nonempty purpose", function()
  test.error(function() dpapi.protect(fixture, "") end, "purpose must be nonempty")
end)

test.test("A protected file can be replaced under an exclusive lock", function()
  local path = USERDIR .. PATHSEP .. "m5-test-" .. system.get_process_id() .. ".dpapi"
  local lock = assert(dpapi.lock(path .. ".lock"))
  local ok, err = pcall(function()
    test.is_nil(dpapi.lock(path .. ".lock"))
    assert(dpapi.write(path, assert(dpapi.protect(fixture, purpose))))
    local replacement = fixture .. "-replaced"
    assert(dpapi.write(path, assert(dpapi.protect(replacement, purpose))))
    local input = assert(io.open(path, "rb"))
    local blob = input:read("*a")
    input:close()
    test.equal(assert(dpapi.unprotect(blob, purpose)), replacement)
  end)
  os.remove(path)
  lock:close()
  assert(ok, err)
end)
