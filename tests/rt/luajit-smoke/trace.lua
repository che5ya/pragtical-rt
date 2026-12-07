-- SPDX-License-Identifier: MIT
local util = require "jit.util"
jit.opt.start("hotloop=2", "hotexit=2")
assert(jit.status(), "JIT cannot be enabled")
local values = {}
for i = 1, 200 do values[i] = i end
local function total(values)
  local result = 0
  for i = 1, #values do result = result + values[i] end
  return result
end
for _ = 1, 20 do assert(total(values) == 20100) end
assert(util.traceinfo(1), "no native trace was compiled")
print("PASS LuaJIT native trace execution")

jit.flush()
local function sum_with_branch(values, cutoff)
  local result = 0
  for i = 1, #values do
    if i > cutoff then
      result = result - values[i]
    else
      result = result + values[i]
    end
  end
  return result
end
for _ = 1, 25 do assert(sum_with_branch(values, 100) == -10000) end
local trace = 1
local info = util.traceinfo(trace)
while info do
  if info.linktype == "root" or info.linktype == "stitch" then
    print("PASS LuaJIT trace exits and linked traces")
    return
  end
  trace = trace + 1
  info = util.traceinfo(trace)
end
error("no linked trace was compiled")
