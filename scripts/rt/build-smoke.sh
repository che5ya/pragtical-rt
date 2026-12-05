#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
toolchain=$(cd "${1:?Usage: build-smoke.sh TOOLCHAIN_DIRECTORY [OUTPUT_DIRECTORY]}" && pwd)
output=${2:-"$repo/build-rt-smoke"}
mkdir -p "$output"
output=$(cd "$output" && pwd)
bin="$toolchain/bin"
compiler="$bin/armv7-w64-mingw32-clang"

flags=(-std=c11 -O2 -Wall -Wextra -Werror -static -march=armv7-a -mthumb
  -D_WIN32_WINNT=0x0603 -DWINVER=0x0603
  -Wl,--major-os-version,6,--minor-os-version,3,--major-subsystem-version,6,--minor-subsystem-version,3)
source="$repo/tests/rt/smoke/win32.c"
"$compiler" "${flags[@]}" -mconsole "$source" -lws2_32 -o "$output/console.exe"
"$compiler" "${flags[@]}" -DRT_GUI -mwindows -municode "$source" -lws2_32 -luser32 -o "$output/gui.exe"
"$compiler" --version > "$output/toolchain.txt"

for target in console gui; do
  "$bin/llvm-readobj" --file-headers --coff-imports --unwind "$output/$target.exe" > "$output/$target.pe.txt"
done
python3 "$repo/scripts/rt/check-smoke-pe.py" "$output"
"$bin/llvm-objdump" --disassemble "$output/console.exe" > "$output/console.disassembly.txt"
cp -- "$repo/tests/rt/smoke/README.md" "$output/README.md"
mkdir -p "$output/LICENSES"
cp -- "$repo/LICENSE" "$output/LICENSES/Pragtical.txt"
cp -- "$toolchain/LICENSE.TXT" "$output/LICENSES/LLVM.txt"
cp -- "$toolchain"/armv7-w64-mingw32/share/mingw32/COPYING*.txt "$output/LICENSES/"
(
  cd "$output"
  sha256sum console.exe gui.exe > SHA256SUMS.txt
  zip -q -X -FS pragtical-rt-win32-smoke.zip console.exe gui.exe console.pe.txt gui.pe.txt \
    console.disassembly.txt toolchain.txt SHA256SUMS.txt README.md LICENSES/*.txt
)
