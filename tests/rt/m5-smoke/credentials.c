// SPDX-License-Identifier: MIT
#define WIN32_LEAN_AND_MEAN
#include <windows.h>
#include <bcrypt.h>
#include <wincrypt.h>

#include <stdbool.h>
#include <stdio.h>
#include <string.h>

static bool pkce_challenge_matches(void) {
  // RFC 7636 Appendix B, SHA-256 and base64url without padding.
  BYTE verifier[] = "dBjftJeZ4CVP-mB92K27uhbUJU1p1r_wW1gFWFOEjXk";
  const char expected[] = "E9Melhoa2OwvFrEMTJguCHaoeK1t8URWbuGJSstw-cM";
  BCRYPT_ALG_HANDLE provider = NULL;
  BCRYPT_HASH_HANDLE hash = NULL;
  BYTE digest[32];

  NTSTATUS status = BCryptOpenAlgorithmProvider(&provider, BCRYPT_SHA256_ALGORITHM, NULL, 0);
  if (BCRYPT_SUCCESS(status)) {
    status = BCryptCreateHash(provider, &hash, NULL, 0, NULL, 0, 0);
  }
  if (BCRYPT_SUCCESS(status)) {
    status = BCryptHashData(hash, verifier, sizeof(verifier) - 1, 0);
  }
  if (BCRYPT_SUCCESS(status)) {
    status = BCryptFinishHash(hash, digest, sizeof(digest), 0);
  }
  if (hash) BCryptDestroyHash(hash);
  if (provider) BCryptCloseAlgorithmProvider(provider, 0);
  if (!BCRYPT_SUCCESS(status)) return false;

  char encoded[45];
  DWORD length = sizeof(encoded);
  if (!CryptBinaryToStringA(digest, sizeof(digest), CRYPT_STRING_BASE64 | CRYPT_STRING_NOCRLF,
                            encoded, &length)) {
    return false;
  }
  for (char *character = encoded; *character; ++character) {
    if (*character == '+') *character = '-';
    else if (*character == '/') *character = '_';
    else if (*character == '=') {
      *character = '\0';
      break;
    }
  }
  return strcmp(encoded, expected) == 0;
}

static void release_blob(DATA_BLOB *blob) {
  if (!blob->pbData) return;
  SecureZeroMemory(blob->pbData, blob->cbData);
  LocalFree(blob->pbData);
}

static bool dpapi_round_trip(DATA_BLOB *input) {
  BYTE domain[] = "Pragtical RT M5 DPAPI test";
  DATA_BLOB entropy = { sizeof(domain) - 1, domain };
  DATA_BLOB protected = { 0 }, restored = { 0 }, wrong_context = { 0 };
  bool recovered = false;
  bool rejected = false;

  // Omitting CRYPTPROTECT_LOCAL_MACHINE binds the blob to the current user.
  if (CryptProtectData(input, NULL, &entropy, NULL, NULL, CRYPTPROTECT_UI_FORBIDDEN, &protected)) {
    if (CryptUnprotectData(&protected, NULL, &entropy, NULL, NULL,
                           CRYPTPROTECT_UI_FORBIDDEN, &restored)) {
      recovered = restored.cbData == input->cbData
        && memcmp(restored.pbData, input->pbData, input->cbData) == 0;
    }
    domain[0] ^= 1;
    rejected = !CryptUnprotectData(&protected, NULL, &entropy, NULL, NULL,
                                   CRYPTPROTECT_UI_FORBIDDEN, &wrong_context);
  }

  release_blob(&wrong_context);
  release_blob(&restored);
  release_blob(&protected);
  puts(recovered ? "PASS DPAPI current-user round trip" : "FAIL DPAPI current-user round trip");
  puts(rejected ? "PASS DPAPI wrong entropy rejected" : "FAIL DPAPI wrong entropy rejected");
  return recovered && rejected;
}

int main(void) {
  BYTE first[32] = { 0 }, second[32] = { 0 };
  NTSTATUS first_status = BCryptGenRandom(NULL, first, sizeof(first), BCRYPT_USE_SYSTEM_PREFERRED_RNG);
  NTSTATUS second_status = BCryptGenRandom(NULL, second, sizeof(second), BCRYPT_USE_SYSTEM_PREFERRED_RNG);
  bool rng = BCRYPT_SUCCESS(first_status) && BCRYPT_SUCCESS(second_status)
    && memcmp(first, second, sizeof(first)) != 0;
  puts(rng ? "PASS system random generation" : "FAIL system random generation");

  bool pkce = pkce_challenge_matches();
  puts(pkce ? "PASS PKCE S256 RFC 7636 vector" : "FAIL PKCE S256 RFC 7636 vector");

  DATA_BLOB sample = { sizeof(first), first };
  bool dpapi = dpapi_round_trip(&sample);
  SecureZeroMemory(first, sizeof(first));
  SecureZeroMemory(second, sizeof(second));
  return (rng && pkce && dpapi) ? 0 : 1;
}
