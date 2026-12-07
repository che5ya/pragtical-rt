-- SPDX-License-Identifier: MIT
local test = require "core.test"

test.test("Editor runs LuaJIT and resolves its Win32 FFI exports", function()
  test.equal(jit.os, "Windows")
  test.equal(jit.arch, "armv7m")
  test.ok(jit.status(), "expected native trace compilation to be enabled")
  test.equal(type(system.get_time), "function", "expected the native Lua timer binding")
  test.equal(type(system.sleep), "function", "expected the native Lua sleep binding")
  test.equal(type(system.wait_event_lua), "nil", "unexpected FFI event override")
  local ffi = require "ffi"
  ffi.cdef "double system_get_time_ffi(void);"
  local start = ffi.C.system_get_time_ffi()
  test.ok(start >= 0)
  test.ok(ffi.C.system_get_time_ffi() >= start)
end)
