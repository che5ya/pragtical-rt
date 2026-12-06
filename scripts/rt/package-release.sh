#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

if [[ $# != 4 || ! $3 =~ ^rt-[0-9]+\.[0-9]+\.[0-9]+\.[0-9]+$ ]]; then
  echo "Usage: $0 LLVM_MINGW_DIRECTORY M6_VALIDATION_ZIP rt-X.Y.Z.REVISION OUTPUT_DIRECTORY" >&2
  exit 2
fi

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
toolchain=$(realpath "$1")
validation=$(realpath "$2")
tag=$3
output=$(realpath -m "$4")
name="pragtical-$tag-winrt81-arm32.zip"
[[ -z $(git -C "$repo" status --porcelain --untracked-files=no) ]]
commit=$(git -C "$repo" rev-parse HEAD)
mkdir -p "$output"
work=$(mktemp -d "$output/.release.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
base="$work/validated"
release="$work/release"

unzip -q "$validation" -d "$base"
(cd "$base" && sha256sum --check --status SHA256SUMS.txt)
mkdir -p "$release/user"
cp -a "$base/"{data,doc,LICENSES,pragtical.exe,pragtical.com} "$release/"

# The user directory holds settings, credentials and sessions created on the device.
cp -a "$base/user/plugins/assistant" "$release/data/plugins/"
cp "$repo/tests/rt/openai-probe/rt_openai_probe.lua" "$release/data/plugins/rt_openai.lua"
cp "$repo/tests/rt/m5-smoke/rt_chatgpt_plan.lua" "$release/data/plugins/rt_chatgpt.lua"
cp "$repo/tests/rt/m6-smoke/rt_cursor_cloud.lua" "$release/data/plugins/rt_cursor_cloud.lua"
cp "$repo/data/core/"{cursor_cloud,cursor_jobs}.lua "$release/data/core/"
cp "$repo/docs/rt/RELEASE.md" "$release/README-RT.md"
cp "$base/user/README.md" "$release/user/"

{
  printf 'Release tag: %s\nRelease source: %s\n' "$tag" "$commit"
  printf 'Validated M6 ZIP SHA-256: %s\n' "$(sha256sum "$validation" | cut -d ' ' -f 1)"
  cat "$base/evidence/BUILD-INFO.txt" "$base/evidence/CA-INFO.txt"
  sed -n '/^Assistant: /p; /^Compatibility patch SHA-256: /p' "$base/evidence/ASSISTANT-INFO.txt"
} > "$release/BUILD-INFO.txt"

for binary in pragtical.exe pragtical.com; do
  cmp "$base/$binary" "$release/$binary"
  report="$release/$binary.pe.txt"
  "$toolchain/bin/llvm-readobj" --file-headers --coff-imports "$release/$binary" |
    sed "s|$release/||g" > "$report"
  grep -Fq 'Machine: IMAGE_FILE_MACHINE_ARMNT (0x1C4)' "$report"
  grep -Fq 'Magic: 0x10B' "$report"
  grep -Fq 'MajorOperatingSystemVersion: 6' "$report"
  grep -Fq 'MinorOperatingSystemVersion: 3' "$report"
done
grep -Fq 'Subsystem: IMAGE_SUBSYSTEM_WINDOWS_GUI' "$release/pragtical.exe.pe.txt"
grep -Fq 'Subsystem: IMAGE_SUBSYSTEM_WINDOWS_CUI' "$release/pragtical.com.pe.txt"
mapfile -t binaries < <(find "$release" -type f \( -iname '*.exe' -o -iname '*.com' -o -iname '*.dll' \) -printf '%P\n' | sort)
[[ "${binaries[*]}" == "pragtical.com pragtical.exe" ]]
[[ $(find "$release/user" -type f -printf '%P\n') == "README.md" ]]
test -s "$release/data/cacert.pem"
test -z "$(find "$release" -type f \( -iname '*.dpapi' -o -iname '*.pdb' -o -iname 'Run-*-Validation.cmd' \) -print -quit)"

(
  cd "$release"
  find . -type f -print0 | sort -z | xargs -0 sha256sum > "$work/SHA256SUMS.txt"
  cp "$work/SHA256SUMS.txt" .
  sha256sum --check --status SHA256SUMS.txt
  zip -qr -X "$work/$name" .
)
unzip -tq "$work/$name"
(cd "$work" && sha256sum "$name" > "$name.sha256")
mv "$work/$name" "$work/$name.sha256" "$output/"
cat "$output/$name.sha256"
