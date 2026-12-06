#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

if [[ $# != 5 ]]; then
  echo "Usage: $0 LLVM_MINGW_DIRECTORY M5_ZIP M7_RUST_SMOKE_DIRECTORY RUST_TOOLCHAIN_DIRECTORY OUTPUT_ZIP" >&2
  exit 2
fi

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
llvm=$(realpath "$1")
base=$(realpath "$2")
m7=$(realpath "$3")
rust=$(realpath "$4")
output=$(realpath -m "$5")
fixture="$repo/tests/rt/m8-validation"
mkdir -p "$(dirname "$output")"
work=$(mktemp -d "$(dirname "$output")/.m7-m8.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
stage="$work/stage"
unzip -q "$base" -d "$stage"
(cd "$stage" && sha256sum --check --status SHA256SUMS.txt)
test -f "$stage/user/plugins/rt_chatgpt_plan.lua"
rm -f "$stage/Run-M4-Validation.cmd" "$stage/Run-M5-Validation.cmd" \
  "$stage/README-M4.txt" "$stage/README-M5.txt" "$stage/SHA256SUMS.txt"

cp "$m7/m7-rust-smoke.exe" "$stage/"
cp "$fixture/rt_m8_validation.lua" "$stage/user/plugins/"
{
  printf '\357\273\277'
  sed 's/$/\r/' "$fixture/README-M7-M8.txt"
} > "$stage/README-M7-M8.txt"
sed 's/$/\r/' "$fixture/Run-M7-M8-Validation.cmd" > "$stage/Run-M7-M8-Validation.cmd"
mkdir -p "$stage/LICENSES/Rust"
cp "$rust/share/doc/rust/COPYRIGHT-library.html" "$stage/LICENSES/Rust/"
cp -a "$rust/share/doc/rust/licenses" "$stage/LICENSES/Rust/"

"$llvm/bin/armv7-w64-mingw32-clang" -std=c11 -O2 -Wall -Wextra -Werror \
  -Wl,--major-os-version,6,--minor-os-version,3,--major-subsystem-version,6,--minor-subsystem-version,3 \
  "$fixture/observe.c" -o "$stage/m8-observer.exe"

for file in pragtical.exe pragtical.com m7-rust-smoke.exe m8-observer.exe; do
  "$llvm/bin/llvm-readobj" --file-headers --coff-imports "$stage/$file" |
    sed "s|$stage/||g" > "$stage/evidence/$file.pe.txt"
  grep -Fq 'Machine: IMAGE_FILE_MACHINE_ARMNT (0x1C4)' "$stage/evidence/$file.pe.txt"
  grep -Fq 'Magic: 0x10B' "$stage/evidence/$file.pe.txt"
  grep -Fq 'MajorOperatingSystemVersion: 6' "$stage/evidence/$file.pe.txt"
  grep -Fq 'MinorOperatingSystemVersion: 3' "$stage/evidence/$file.pe.txt"
done
grep -Fq 'Subsystem: IMAGE_SUBSYSTEM_WINDOWS_GUI' "$stage/evidence/pragtical.exe.pe.txt"
for file in pragtical.com m7-rust-smoke.exe m8-observer.exe; do
  grep -Fq 'Subsystem: IMAGE_SUBSYSTEM_WINDOWS_CUI' "$stage/evidence/$file.pe.txt"
done
grep -Fq 'Symbol: BCryptGenRandom ' "$stage/evidence/m7-rust-smoke.exe.pe.txt"
grep -Fq 'Symbol: K32GetProcessMemoryInfo ' "$stage/evidence/m8-observer.exe.pe.txt"
mapfile -t binaries < <(find "$stage" -type f \( -iname '*.exe' -o -iname '*.com' -o -iname '*.dll' \) -printf '%P\n' | sort)
[[ "${binaries[*]}" == "m7-rust-smoke.exe m8-observer.exe pragtical.com pragtical.exe" ]]

python3 - "$stage/m8-project" <<'PY'
from pathlib import Path
import sys

project = Path(sys.argv[1])
files = project / "files"
files.mkdir(parents=True)
(project / "welcome.txt").write_text(
    "Surface RT editor validation\n"
    "The editor runs its checks on the supplied test files and closes when finished.\n",
    encoding="utf-8",
)
for index in range(1, 1001):
    token = "M8_SEARCH_FIXTURE" if index <= 10 else "M8 sample text"
    (files / f"{index:04d}.txt").write_text(
        f"Fixture {index:04d}\n{token}\n", encoding="utf-8",
    )
PY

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
