/* SPDX-License-Identifier: MIT */
#include <stdarg.h>

#ifdef _WIN32
#define EXPORT __declspec(dllexport)
#else
#define EXPORT __attribute__((visibility("default")))
#endif

EXPORT int rt_sum(int a, int b) {
  return a + b;
}

EXPORT double rt_scale(double value, double factor) {
  return value * factor;
}

EXPORT double rt_sum_varargs(int count, ...) {
  va_list args;
  va_start(args, count);
  double total = 0.0;
  for (int i = 0; i < count; ++i) total += va_arg(args, double);
  va_end(args);
  return total;
}

EXPORT double rt_call(double (*callback)(int, double), int count, double value) {
  return callback(count, value);
}
