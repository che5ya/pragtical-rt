#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
if [[ $# != 2 ]]; then
  echo "Usage: build-m5-smoke.sh TOOLCHAIN_DIRECTORY OUTPUT_DIRECTORY" >&2
  exit 2
fi
bin=$(cd "$1/bin" && pwd)
mkdir -p "$2"
output=$(cd "$2" && pwd)
probe="$output/m5-credentials.exe"

"$bin/armv7-w64-mingw32-clang" -std=c11 -O2 -Wall -Wextra -Werror -static \
  -march=armv7-a -mthumb -D_WIN32_WINNT=0x0603 -DWINVER=0x0603 \
  -Wl,--major-os-version,6,--minor-os-version,3,--major-subsystem-version,6,--minor-subsystem-version,3 \
  -mconsole -I "$repo/src" "$repo/tests/rt/m5-smoke/credentials.c" -lbcrypt -lcrypt32 -o "$probe"
"$bin/llvm-readobj" --file-headers --coff-imports "$probe" > "$output/m5-credentials.pe.txt"

python3 - "$output/m5-credentials.pe.txt" <<'PY'
import re
import sys
from pathlib import Path

report = Path(sys.argv[1]).read_text(encoding="utf-8")
for field in (
    r"Machine: IMAGE_FILE_MACHINE_ARMNT \(0x1C4\)",
    r"Magic: 0x10B",
    r"MajorOperatingSystemVersion: 6\s+MinorOperatingSystemVersion: 3",
    r"MajorSubsystemVersion: 6\s+MinorSubsystemVersion: 3",
    r"Subsystem: IMAGE_SUBSYSTEM_WINDOWS_CUI",
):
    if not re.search(field, report):
        raise SystemExit(f"M5 credentials probe: missing PE field {field}")
expected = {"bcrypt.dll", "crypt32.dll", "kernel32.dll", "msvcrt.dll"}
imports = {dll.lower() for dll in re.findall(r"^\s*Name: (\S+\.dll)\s*$", report, re.I | re.M)}
if imports != expected:
    raise SystemExit(f"M5 credentials probe: unexpected DLL set: {sorted(imports)}")
for symbol in ("BCryptGenRandom", "BCryptFinishHash", "CryptProtectData", "CryptUnprotectData"):
    if not re.search(rf"Symbol: {symbol}\b", report):
        raise SystemExit(f"M5 credentials probe: missing import {symbol}")
print("M5 credentials probe: PE32 ARMNT, Windows 8.1, CNG and DPAPI imports verified")
PY
sha256sum "$probe"
