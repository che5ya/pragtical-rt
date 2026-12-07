-- SPDX-License-Identifier: MIT
assert(type(jit) == "table", "LuaJIT runtime required")
assert(jit.arch == "armv7m" or jit.arch == "arm", "32-bit ARM runtime required")
jit.off()
local status = jit.status()
assert(not status, "JIT must be disabled for the interpreter test")

local function recurse(n)
  if n == 0 then return 1 end
  return n * recurse(n - 1)
end
local sum = 0
local values = { tag = "WinRT", 2, 3, 5, 7 }
for _, value in ipairs(values) do sum = sum + value end
assert(sum == 17 and recurse(7) == 5040 and values.tag:sub(4) == "RT")
local worker = coroutine.create(function()
  local value = coroutine.yield(42)
  return value + 1
end)
local first, yielded = coroutine.resume(worker)
local second, returned = coroutine.resume(worker, 99)
assert(first and yielded == 42 and second and returned == 100)
local ok, message = pcall(error, "expected probe error")
assert(not ok and tostring(message):find("expected probe error", 1, true))
assert(require("bit").bxor(0x1234, 0x4321) == 0x5115)
print("PASS LuaJIT ARM32 interpreter, coroutine and protected calls")

local original, renamed = "한글-luajit.tmp", "한글-luajit-rename.tmp"
local contents = "Windows RT 한글\n"
local file = assert(io.open(original, "wb"))
assert(file:write(contents))
assert(file:close())
assert(os.rename(original, renamed))
file = assert(io.open(renamed, "rb"))
assert(file:read("*a") == contents)
assert(file:close())
assert(os.remove(renamed))
print("PASS LuaJIT Unicode file write, rename and reopen")
