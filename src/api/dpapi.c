// SPDX-License-Identifier: MIT
#define WIN32_LEAN_AND_MEAN
#include <SDL3/SDL.h>
#include <stdio.h>
#include <string.h>
#include <wchar.h>
#include "api.h"
#include "utils/win_dpapi.h"

#define DPAPI_LOCK "DpapiLock"

static LPWSTR file_path(lua_State *L, int argument) {
  size_t length;
  const char *path = luaL_checklstring(L, argument, &length);
  luaL_argcheck(L, length > 0 && strlen(path) == length, argument, "invalid file path");
  int wide_length = MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, NULL, 0);
  if (!wide_length) return NULL;
  LPWSTR wide = SDL_malloc((size_t) wide_length * sizeof(WCHAR));
  if (!wide) return NULL;
  if (MultiByteToWideChar(CP_UTF8, MB_ERR_INVALID_CHARS, path, -1, wide, wide_length)) return wide;
  SDL_free(wide);
  return NULL;
}

static int close_lock(lua_State *L) {
  HANDLE *handle = luaL_checkudata(L, 1, DPAPI_LOCK);
  if (*handle != INVALID_HANDLE_VALUE) {
    CloseHandle(*handle);
    *handle = INVALID_HANDLE_VALUE;
  }
  return 0;
}

static int f_lock(lua_State *L) {
  HANDLE *handle = lua_newuserdata(L, sizeof(*handle));
  *handle = INVALID_HANDLE_VALUE;
  luaL_setmetatable(L, DPAPI_LOCK);
  LPWSTR path = file_path(L, 1);
  if (path) {
    *handle = CreateFileW(path, GENERIC_READ | DELETE, 0, NULL, OPEN_ALWAYS,
                          FILE_ATTRIBUTE_TEMPORARY | FILE_FLAG_DELETE_ON_CLOSE | FILE_FLAG_OPEN_REPARSE_POINT, NULL);
    SDL_free(path);
  }
  if (*handle != INVALID_HANDLE_VALUE) return 1;
  lua_pushnil(L);
  lua_pushliteral(L, "Could not lock ChatGPT credentials on this host");
  return 2;
}

static int f_write(lua_State *L) {
  size_t size;
  const char *blob = luaL_checklstring(L, 2, &size);
  luaL_argcheck(L, size > 0 && (size_t) (DWORD) size == size, 2, "invalid blob size");
  LPWSTR destination = file_path(L, 1);
  BOOL ok = false;
  if (destination) {
    static volatile LONG sequence;
    char suffix[64];
    int n = snprintf(suffix, sizeof(suffix), ".new-%lu-%ld", GetCurrentProcessId(),
                     InterlockedIncrement(&sequence));
    size_t len = wcslen(destination);
    LPWSTR source = n > 0 && (size_t) n < sizeof(suffix)
      ? SDL_malloc((len + (size_t) n + 1) * sizeof(WCHAR)) : NULL;
    if (source) {
      memcpy(source, destination, len * sizeof(WCHAR));
      for (int i = 0; i <= n; i++) source[len + i] = (WCHAR) suffix[i];
      HANDLE file = CreateFileW(source, GENERIC_WRITE, 0, NULL, CREATE_NEW,
                                FILE_ATTRIBUTE_TEMPORARY | FILE_FLAG_OPEN_REPARSE_POINT, NULL);
      if (file != INVALID_HANDLE_VALUE) {
        DWORD written = 0;
        ok = WriteFile(file, blob, (DWORD) size, &written, NULL)
          && written == size && FlushFileBuffers(file);
        if (!CloseHandle(file)) ok = false;
        if (ok) ok = MoveFileExW(source, destination, MOVEFILE_REPLACE_EXISTING | MOVEFILE_WRITE_THROUGH);
        if (!ok) DeleteFileW(source);
      }
      SDL_free(source);
    }
  }
  SDL_free(destination);
  if (ok) { lua_pushboolean(L, true); return 1; }
  lua_pushnil(L);
  lua_pushliteral(L, "Could not replace ChatGPT credentials");
  return 2;
}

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
    { "lock", f_lock },
    { "write", f_write },
    { NULL, NULL }
  };
  luaL_newmetatable(L, DPAPI_LOCK);
  lua_pushcfunction(L, close_lock);
  lua_setfield(L, -2, "__gc");
  lua_newtable(L);
  lua_pushcfunction(L, close_lock);
  lua_setfield(L, -2, "close");
  lua_setfield(L, -2, "__index");
  lua_pop(L, 1);
  luaL_newlib(L, functions);
  return 1;
}
