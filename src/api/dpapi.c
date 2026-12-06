// SPDX-License-Identifier: MIT
#define WIN32_LEAN_AND_MEAN
#include "api.h"
#include "utils/win_dpapi.h"

static int push_output(lua_State *L) {
  const DATA_BLOB *output = lua_touserdata(L, 1);
  lua_pushlstring(L, (const char *) output->pbData, output->cbData);
  return 1;
}

static int transform(lua_State *L, bool protect) {
  size_t size, purpose_size;
  const char *bytes = luaL_checklstring(L, 1, &size);
  const char *purpose_bytes = luaL_checklstring(L, 2, &purpose_size);
  luaL_argcheck(L, (size_t) (DWORD) size == size, 1, "data is too large");
  luaL_argcheck(L, purpose_size > 0 && (size_t) (DWORD) purpose_size == purpose_size,
                2, "purpose must be nonempty and fit a Windows data blob");

  DATA_BLOB input = { (DWORD) size, (BYTE *) bytes };
  DATA_BLOB purpose = { (DWORD) purpose_size, (BYTE *) purpose_bytes };
  DATA_BLOB output = { 0 };
  DWORD error = win_dpapi_transform(protect, &input, &purpose, &output);
  if (error != ERROR_SUCCESS) {
    win_dpapi_release(&output);
    lua_pushnil(L);
    lua_pushfstring(L, "DPAPI %s failed (Windows error %d)",
                    protect ? "protect" : "unprotect", (int) error);
    return 2;
  }

  // Release the Windows buffer even if allocating the Lua string fails.
  lua_pushcfunction(L, push_output);
  lua_pushlightuserdata(L, &output);
  int status = lua_pcall(L, 1, 1, 0);
  win_dpapi_release(&output);
  if (status != LUA_OK) return lua_error(L);
  return 1;
}

static int f_protect(lua_State *L) {
  return transform(L, true);
}

static int f_unprotect(lua_State *L) {
  return transform(L, false);
}

int luaopen_dpapi(lua_State *L) {
  static const luaL_Reg functions[] = {
    { "protect", f_protect },
    { "unprotect", f_unprotect },
    { NULL, NULL }
  };
  luaL_newlib(L, functions);
  return 1;
}
