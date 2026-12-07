#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail
export LC_ALL=C

if [[ $# != 3 && ( $# != 4 || ${4-} != --portable ) ]]; then
  echo 'Usage: package-winrt-release.sh VALIDATION_ZIP EXPECTED_SHA256 OUTPUT_ZIP [--portable]' >&2
  exit 2
fi

validation=$(realpath "$1")
expected_hash="$2"
output=$(realpath -m "$3")
edition=${4-}
[[ $output != "$validation" ]]
actual_hash=$(sha256sum < "$validation")
if [[ ${actual_hash%% *} != "$expected_hash" ]]; then
  echo 'The validation ZIP does not match the approved SHA-256.' >&2
  exit 1
fi

mkdir -p "$(dirname "$output")"
work=$(mktemp -d "$(dirname "$output")/.rt-release.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
stage="$work/stage"
unzip -q "$validation" -d "$work/validation"

(
  cd "$work/validation"
  sha256sum --check --status SHA256SUMS.txt
  grep -Fx 'Edition: Pragtical WinRT LuaJIT' evidence/BUILD-INFO.txt >/dev/null
  test -f setup.exe
  test -f payload/pragtical.exe
  test -f payload/pragtical.com
  test -f payload/data/plugins/plugin_manager/ppm.arm-windows.exe
  test -f payload/data/cacert.pem
  if [[ $edition == --portable ]]; then
    mv payload "$stage"
  else
    mkdir "$stage"
    mv setup.exe payload "$stage/"
  fi
  cp evidence/BUILD-INFO.txt "$stage/BUILD-INFO.txt"
)

if [[ $edition == --portable ]]; then
  repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
  mkdir "$stage/user"
  cp "$repo/resources/portable/README.md" "$stage/user/README.md"
  sed 's/$/\r/' > "$stage/Pragtical-Portable.cmd" <<'CMD'
@echo off
setlocal
set "PPM_CERTS=%~dp0data\cacert.pem"
start "" "%~dp0pragtical.exe"
CMD
  sed 's/$/\r/' > "$stage/README-RT.txt" <<'README'
Pragtical Portable for Windows RT 8.1 ARM32

Use a Windows RT 8.1 device configured to run third-party ARM32 desktop apps.
Extract the entire ZIP to a writable folder and run Pragtical-Portable.cmd.
The launcher configures the bundled CA certificates for Plugin Manager.
The editor stores its settings and plugins in the adjacent user folder.
From a command prompt, run pragtical.com to use the editor's CLI.

For updates, close Pragtical, extract the new ZIP to a new writable folder,
then copy your user folder to the new location.

LuaJIT starts in interpreter mode with FFI available. You can add the
Assistant plugin through Plugin Manager. Its OpenAI provider uses an API key.

See BUILD-INFO.txt for the source revision and SHA256SUMS.txt for file hashes.
README
else
  sed 's/$/\r/' > "$stage/README-RT.txt" <<'README'
Pragtical for Windows RT 8.1 ARM32

Use a Windows RT 8.1 device configured to run third-party ARM32 desktop apps.
Extract the entire ZIP and run setup.exe. Open Pragtical WinRT LuaJIT from
the Start screen. Setup installs the editor for your Windows account.

For updates, close Pragtical and run setup.exe again. To remove the editor,
use Programs and Features in Control Panel. Both operations keep the profile
at %LOCALAPPDATA%\Pragtical WinRT LuaJIT\user.

LuaJIT starts in interpreter mode with FFI available. You can add the
Assistant plugin through Plugin Manager. Its OpenAI provider uses an API key.

See BUILD-INFO.txt for the source revision and SHA256SUMS.txt for file hashes.
README
fi

(
  cd "$stage"
  find . -type f -print0 | sort -z | xargs -0 sha256sum > "$work/SHA256SUMS.txt"
  cp "$work/SHA256SUMS.txt" .
  sha256sum --check --status SHA256SUMS.txt
  zip -qr -X "$work/release.zip" .
)
unzip -tq "$work/release.zip"
mv "$work/release.zip" "$output"
(
  cd "$(dirname "$output")"
  sha256sum "$(basename "$output")" > "$(basename "$output").sha256"
)
