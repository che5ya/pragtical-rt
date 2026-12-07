-- SPDX-License-Identifier: MIT
jit.off()
local ffi = require "ffi"
ffi.cdef [[
  int rt_sum(int a, int b);
  double rt_scale(double value, double factor);
  double rt_sum_varargs(int count, ...);
  double rt_call(double (*callback)(int, double), int count, double value);
]]
local module = ffi.load(assert(arg[1], "path to the FFI fixture required"))
assert(module.rt_sum(19, 23) == 42, "integer call")
print("PASS FFI integer call")
assert(module.rt_scale(2.5, 4.0) == 10.0, "double call")
print("PASS FFI hard-float call")
assert(module.rt_sum_varargs(2, ffi.new("double", 2.5), ffi.new("double", 4.0)) == 6.5,
  "variadic call")
print("PASS FFI variadic call")
local callback = ffi.cast("double (*)(int, double)", function(count, value)
  return count * value + 0.5
end)
local result = module.rt_call(callback, 4, 2.5)
callback:free()
assert(result == 10.5, "callback")
print("PASS FFI callback")
