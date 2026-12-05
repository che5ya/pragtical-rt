#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
destination=${1:-"$repo/build-rt-tools"}
mkdir -p "$destination"
destination=$(cd "$destination" && pwd)

if [[ $(uname -s) != Linux || $(uname -m) != x86_64 ]]; then
  echo "This pinned LLVM-MinGW package requires a Linux x86_64 host." >&2
  exit 1
fi
mapfile -t settings < <(python3 - "$repo/docs/rt/sources.lock.json" <<'PY'
import json
import sys
with open(sys.argv[1]) as lock:
    tool = json.load(lock)["toolchain"]
print(tool["url"])
print(tool["sha256"])
PY
)
url=${settings[0]}
sha256=${settings[1]}
archive=${url##*/}
install_dir="$destination/${archive%.tar.xz}"
tmp=$(mktemp -d "$destination/.download.XXXXXX")
trap 'rm -rf -- "$tmp"' EXIT

if [[ ! -f "$destination/$archive" ]]; then
  curl --fail --silent --show-error --location --retry 2 --max-time 300 "$url" -o "$tmp/$archive"
  printf '%s  %s\n' "$sha256" "$tmp/$archive" | sha256sum --check --status
  mv -- "$tmp/$archive" "$destination/$archive"
fi
if ! printf '%s  %s\n' "$sha256" "$destination/$archive" | sha256sum --check --status; then
  echo "LLVM-MinGW archive checksum mismatch: $destination/$archive" >&2
  exit 1
fi
if [[ ! -x "$install_dir/bin/armv7-w64-mingw32-clang" ]]; then
  tar -xf "$destination/$archive" -C "$tmp"
  mv -T -- "$tmp/${archive%.tar.xz}" "$install_dir"
fi
printf '%s\n' "$install_dir"
