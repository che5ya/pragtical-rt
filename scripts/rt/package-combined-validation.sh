#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail
export LC_ALL=C

if [[ $# != 3 ]]; then
  echo 'Usage: package-combined-validation.sh LUAJIT_VALIDATION_ZIP LUA54_VALIDATION_ZIP OUTPUT_ZIP' >&2
  exit 2
fi

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
fixtures="$repo/tests/rt/install-smoke"
luajit=$(realpath "$1")
lua54=$(realpath "$2")
output=$(realpath -m "$3")
[[ $output != "$luajit" && $output != "$lua54" ]]
mkdir -p "$(dirname "$output")"
work=$(mktemp -d "$(dirname "$output")/.rt-combined.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
stage="$work/stage"
mkdir "$stage"

for edition in LuaJIT Lua54; do
  archive=$luajit
  product='Pragtical WinRT LuaJIT'
  if [[ $edition == Lua54 ]]; then
    archive=$lua54
    product='Pragtical WinRT'
  fi
  directory="$stage/$edition"
  unzip -q "$archive" -d "$directory"
  (
    cd "$directory"
    sha256sum --check --status SHA256SUMS.txt
    tr -d '\r' < Validation-Profile.cmd | grep -Fx "set \"RT_PRODUCT=$product\"" >/dev/null
    test -f setup.exe
    test -f payload/pragtical.com
    rm SHA256SUMS.txt
    sed 's/$/\r/' "$fixtures/Run-Install-Validation.cmd" > Run-Install-Validation.cmd
  )
done
test -f "$stage/LuaJIT/evidence/luajit/Run-LuaJIT-Validation.cmd"
test ! -e "$stage/Lua54/evidence/luajit"

sed 's/$/\r/' "$fixtures/Run-Combined-Validation.cmd" > "$stage/Run-Install-Validation.cmd"
sed 's/$/\r/' "$fixtures/README-Combined.txt" > "$stage/README-RT.txt"
(
  cd "$stage"
  find . -type f -print0 | sort -z | xargs -0 sha256sum > "$work/SHA256SUMS.txt"
  cp "$work/SHA256SUMS.txt" .
  sha256sum --check --status SHA256SUMS.txt
  zip -qr -X "$work/package.zip" .
)
unzip -tq "$work/package.zip"
mv "$work/package.zip" "$output"
sha256sum "$output"
