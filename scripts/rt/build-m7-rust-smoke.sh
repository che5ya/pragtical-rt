#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

if [[ $# != 3 ]]; then
  echo "Usage: $0 LLVM_MINGW_DIRECTORY RUST_1_99_1_TOOLCHAIN_DIRECTORY OUTPUT_DIRECTORY" >&2
  exit 2
fi

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
llvm=$(realpath "$1")
rust=$(realpath "$2")
output=$(realpath -m "$3")
fixture="$repo/tests/rt/m7-smoke/rust-abi"
target=thumbv7a-pc-windows-msvc

"$rust/bin/rustc" --version | grep -Eq '^rustc 1\.99\.1 '
test -d "$rust/lib/rustlib/src/rust/library"
mkdir -p "$output"
work=$(mktemp -d "$output/.rust-smoke.XXXXXX")
trap 'rm -rf -- "$work"' EXIT

# Build std from a private toolchain copy so its sources match the host compiler.
cp -a --reflink=auto "$rust" "$work/rust"
patch --directory="$work/rust/lib/rustlib/src/rust" --strip=1 --fuzz=0 \
  --input="$repo/patches/rt/rust-1.99.1-arm32-rt-rng.patch"
cp -a "$fixture" "$work/probe"
export RUSTC="$work/rust/bin/rustc"
export RUSTFLAGS="-Cpanic=abort -Ctarget-feature=-crt-static"
# This pinned compiler needs Cargo's build-std flag for the tier-3 ARM32 target.
export RUSTC_BOOTSTRAP=1
"$work/rust/bin/cargo" -Z build-std=std,panic_abort build --release --target "$target" \
  --manifest-path "$work/probe/Cargo.toml" --target-dir "$work/target"

"$llvm/bin/armv7-w64-mingw32-clang" \
  -Wl,--major-os-version,6,--minor-os-version,3,--major-subsystem-version,6,--minor-subsystem-version,3 \
  "$fixture/main.c" "$work/target/$target/release/rt_rust_smoke.lib" \
  -luserenv -lws2_32 -ldbghelp -lntdll -lbcrypt -o "$work/m7-rust-smoke.exe"
report="$work/m7-rust-smoke.pe.txt"
"$llvm/bin/llvm-readobj" --file-headers --coff-imports "$work/m7-rust-smoke.exe" |
  sed "s|$work/||g" > "$report"
grep -Fq 'Machine: IMAGE_FILE_MACHINE_ARMNT (0x1C4)' "$report"
grep -Fq 'Magic: 0x10B' "$report"
grep -Fq 'MajorOperatingSystemVersion: 6' "$report"
grep -Fq 'MinorOperatingSystemVersion: 3' "$report"
grep -Fq 'Subsystem: IMAGE_SUBSYSTEM_WINDOWS_CUI' "$report"
grep -Fq 'Symbol: BCryptGenRandom ' "$report"
if grep -Fq 'Symbol: ProcessPrng ' "$report"; then
  echo "Unexpected ProcessPrng import in ARM32 Rust smoke" >&2
  exit 1
fi
cp "$work/m7-rust-smoke.exe" "$report" "$output/"
