// SPDX-License-Identifier: MIT
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <bcrypt.h>
#include <string.h>
#include "api.h"

static bool sha256(const char *bytes, size_t size, UCHAR digest[32]) {
  if ((size_t) (ULONG) size != size) return false;
  BCRYPT_ALG_HANDLE provider = NULL;
  BCRYPT_HASH_HANDLE hash = NULL;
  NTSTATUS status = BCryptOpenAlgorithmProvider(&provider, BCRYPT_SHA256_ALGORITHM, NULL, 0);
  if (BCRYPT_SUCCESS(status)) status = BCryptCreateHash(provider, &hash, NULL, 0, NULL, 0, 0);
  if (BCRYPT_SUCCESS(status)) status = BCryptHashData(hash, (PUCHAR) bytes, (ULONG) size, 0);
  if (BCRYPT_SUCCESS(status)) status = BCryptFinishHash(hash, digest, 32, 0);
  if (hash) BCryptDestroyHash(hash);
  if (provider) BCryptCloseAlgorithmProvider(provider, 0);
  return BCRYPT_SUCCESS(status);
}

static int f_random(lua_State *L) {
  UCHAR bytes[256];
  lua_Integer size = luaL_checkinteger(L, 1);
  luaL_argcheck(L, size > 0 && (size_t) size <= sizeof(bytes), 1, "size must be between 1 and 256");
  if (!BCRYPT_SUCCESS(BCryptGenRandom(NULL, bytes, (ULONG) size, BCRYPT_USE_SYSTEM_PREFERRED_RNG))) {
    SecureZeroMemory(bytes, sizeof(bytes));
    lua_pushnil(L);
    lua_pushliteral(L, "Windows secure random generation failed");
    return 2;
  }
  lua_pushlstring(L, (const char *) bytes, (size_t) size);
  SecureZeroMemory(bytes, sizeof(bytes));
  return 1;
}

static int f_sha256(lua_State *L) {
  size_t size;
  const char *bytes = luaL_checklstring(L, 1, &size);
  UCHAR digest[32];
  if (!sha256(bytes, size, digest)) {
    lua_pushnil(L);
    lua_pushliteral(L, "Windows SHA-256 failed");
    return 2;
  }
  lua_pushlstring(L, (const char *) digest, sizeof(digest));
  return 1;
}

static int f_verify_rs256(lua_State *L) {
  size_t data_size, signature_size, modulus_size, exponent_size;
  const char *data = luaL_checklstring(L, 1, &data_size);
  const char *signature = luaL_checklstring(L, 2, &signature_size);
  const char *modulus = luaL_checklstring(L, 3, &modulus_size);
  const char *exponent = luaL_checklstring(L, 4, &exponent_size);
  UCHAR digest[32];
  if (modulus_size < 256 || modulus_size > 1024 || signature_size != modulus_size ||
      !exponent_size || exponent_size > 8 || !sha256(data, data_size, digest)) {
    lua_pushboolean(L, false);
    return 1;
  }

  const BCRYPT_RSAKEY_BLOB header = {
    BCRYPT_RSAPUBLIC_MAGIC, (ULONG) (modulus_size * 8), (ULONG) exponent_size,
    (ULONG) modulus_size, 0, 0
  };
  UCHAR blob[sizeof(header) + 8 + 1024];
  memcpy(blob, &header, sizeof(header));
  memcpy(blob + sizeof(header), exponent, exponent_size);
  memcpy(blob + sizeof(header) + exponent_size, modulus, modulus_size);

  BCRYPT_ALG_HANDLE provider = NULL;
  BCRYPT_KEY_HANDLE key = NULL;
  NTSTATUS status = BCryptOpenAlgorithmProvider(&provider, BCRYPT_RSA_ALGORITHM, NULL, 0);
  if (BCRYPT_SUCCESS(status)) {
    status = BCryptImportKeyPair(provider, NULL, BCRYPT_RSAPUBLIC_BLOB, &key, blob,
                                (ULONG) (sizeof(header) + exponent_size + modulus_size), 0);
  }
  if (BCRYPT_SUCCESS(status)) {
    BCRYPT_PKCS1_PADDING_INFO padding = { BCRYPT_SHA256_ALGORITHM };
    status = BCryptVerifySignature(key, &padding, digest, sizeof(digest), (PUCHAR) signature,
                                   (ULONG) signature_size, BCRYPT_PAD_PKCS1);
  }
  if (key) BCryptDestroyKey(key);
  if (provider) BCryptCloseAlgorithmProvider(provider, 0);
  lua_pushboolean(L, BCRYPT_SUCCESS(status));
  return 1;
}

int luaopen_auth_crypto(lua_State *L) {
  static const luaL_Reg functions[] = {
    { "random", f_random },
    { "sha256", f_sha256 },
    { "verify_rs256", f_verify_rs256 },
    { NULL, NULL }
  };
  luaL_newlib(L, functions);
  return 1;
}
