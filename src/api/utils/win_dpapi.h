// SPDX-License-Identifier: MIT
#ifndef PRAGTICAL_WIN_DPAPI_H
#define PRAGTICAL_WIN_DPAPI_H

#include <stdbool.h>
#include <windows.h>
#include <wincrypt.h>

// The current Windows user owns the blob. Any caller-supplied purpose is
// passed as optional entropy so a blob from another purpose cannot be loaded.
static inline DWORD win_dpapi_transform(bool protect, DATA_BLOB *input,
                                        DATA_BLOB *purpose, DATA_BLOB *output) {
  const DWORD flags = CRYPTPROTECT_UI_FORBIDDEN;
  BOOL ok = protect
    ? CryptProtectData(input, NULL, purpose, NULL, NULL, flags, output)
    : CryptUnprotectData(input, NULL, purpose, NULL, NULL, flags, output);
  if (ok) return ERROR_SUCCESS;
  DWORD error = GetLastError();
  return error ? error : ERROR_GEN_FAILURE;
}

static inline void win_dpapi_release(DATA_BLOB *blob) {
  if (!blob->pbData) return;
  SecureZeroMemory(blob->pbData, blob->cbData);
  LocalFree(blob->pbData);
  blob->pbData = NULL;
  blob->cbData = 0;
}

#endif
