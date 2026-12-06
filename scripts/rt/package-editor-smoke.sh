#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

if (( $# < 3 || $# > 5 )); then
  echo "Usage: package-editor-smoke.sh TOOLCHAIN_DIRECTORY BUILD_DIRECTORY OUTPUT_ZIP [ASSISTANT_CHECKOUT [CA_CERTIFICATES_DEB]]" >&2
  exit 2
fi

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
bin=$(realpath "$1")/bin
build=$(realpath "$2")
output=$(realpath -m "$3")
network=false
if [[ $# == 5 ]]; then network=true; fi
source_dir=$(python3 - "$build" "$network" <<'PY'
import json
import pathlib
import subprocess
import sys

build = sys.argv[1]
options = {o["name"]: o["value"] for o in json.loads(
    subprocess.check_output(["meson", "introspect", "--buildoptions", build])
)}
required = {"net": sys.argv[2] == "true", "jit": False, "ppm": False, "portable": True,
            "renderer_backend": "surface"}
for name, value in required.items():
    if options.get(name) != value:
        sys.exit(f"Editor smoke package requires {name}={value}")
info = pathlib.Path(build, "meson-info", "meson-info.json")
print(json.loads(info.read_text())["directories"]["source"])
PY
)

mkdir -p "$(dirname "$output")"
work=$(mktemp -d "$(dirname "$output")/.editorsmoke.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
stage="$work/stage"

meson install -C "$build" --no-rebuild --destdir "$stage"
test -f "$stage/data/core/start.lua"
test -d "$stage/user"
if [[ $network == false ]]; then
  test ! -e "$stage/data/core/http.lua"
  test ! -e "$stage/data/core/websocket.lua"
fi

mkdir -p "$stage/smoke-project" "$stage/evidence" "$stage/LICENSES"
if [[ $network == false ]]; then
  cp "$repo/tests/rt/editor-smoke/README-RT.txt" "$stage/"
fi
cp "$repo/tests/rt/editor-smoke/"{sample,second}.txt "$stage/smoke-project/"
if [[ $# == 4 ]]; then
  "$repo/scripts/rt/stage-assistant-smoke.sh" "$4" "$stage"
elif [[ $# == 5 ]]; then
  "$repo/scripts/rt/stage-openai-probe.sh" "$4" "$stage" "$5"
  for lib in SDL3_net-3.2.0 mbedtls-4.2.0; do
    if [[ $lib == SDL3_net-3.2.0 ]]; then notice=LICENSE.txt; else notice=LICENSE; fi
    cp "$source_dir/subprojects/$lib/$notice" "$stage/LICENSES/$lib.txt"
  done
fi

for file in pragtical.exe pragtical.com; do
  # Keep unwind tables and retain the unstripped build output on the host.
  "$bin/llvm-strip" --strip-debug "$stage/$file"
  report="$stage/evidence/$file.pe.txt"
  "$bin/llvm-readobj" --file-headers --coff-imports "$stage/$file" |
    sed "s|$stage/||g" > "$report"
  grep -Fq 'Machine: IMAGE_FILE_MACHINE_ARMNT (0x1C4)' "$report"
  grep -Fq 'Magic: 0x10B' "$report"
  grep -Fq 'MajorOperatingSystemVersion: 6' "$report"
  grep -Fq 'MinorOperatingSystemVersion: 3' "$report"
done

# Verify both Windows subsystems and reject unexpected executable dependencies in the ZIP.
grep -Fq 'Subsystem: IMAGE_SUBSYSTEM_WINDOWS_GUI' "$stage/evidence/pragtical.exe.pe.txt"
grep -Fq 'Subsystem: IMAGE_SUBSYSTEM_WINDOWS_CUI' "$stage/evidence/pragtical.com.pe.txt"
mapfile -t binaries < <(find "$stage" -type f \( -iname '*.exe' -o -iname '*.com' -o -iname '*.dll' \) -printf '%P\n' | sort)
[[ "${binaries[*]}" == "pragtical.com pragtical.exe" ]]

cp "$repo/LICENSE" "$stage/LICENSES/Pragtical.txt"
cp "$bin/../LICENSE.TXT" "$stage/LICENSES/LLVM.txt"
cp "$bin"/../armv7-w64-mingw32/share/mingw32/COPYING*.txt "$stage/LICENSES/"
while read -r notice file; do
  cp "$source_dir/subprojects/$file" "$stage/LICENSES/$notice"
done <<'NOTICES'
SDL3.txt sdl3/LICENSE.txt
SDL3_image.txt SDL3_image-3.4.8/LICENSE.txt
SDL3_mixer.txt SDL3_mixer-3.2.4/LICENSE.txt
FreeType.txt freetype-2.15.0/docs/FTL.TXT
HarfBuzz.txt harfbuzz-13.0.1/COPYING
Opus.txt opus-1.6.1/COPYING
Opusfile.txt opusfile-0.12/COPYING
Ogg.txt libogg-1.3.6/COPYING
libpng.txt libpng-1.6.59/LICENSE
PCRE2.txt pcre2-10.49/COPYING
uchardet.txt uchardet-0.0.8/COPYING
zlib.txt zlib-1.3.2/LICENSE
Lua.html lua-5.4.8/doc/readme.html
linenoise.txt linenoise/COPYING
linenoise-upstream.txt linenoise/linenoise/LICENSE
Widget.txt widget/LICENSE
Colors.txt colors/LICENSE
Plugins.txt plugins/LICENSE
NOTICES
sed -n '1,/^#define LUA_BITOP_VERSION/{/^#define LUA_BITOP_VERSION/d;p;}' \
  "$source_dir/src/compat/ljbitlib.c" > "$stage/LICENSES/BitOp.txt"
{
  printf 'Upstream commit: '
  git -C "$source_dir" rev-parse HEAD
  printf 'Tracked changes SHA-256: '
  git -C "$source_dir" diff HEAD -- | sha256sum | cut -d ' ' -f 1
  printf 'Configuration: Windows ARM32, surface, Lua 5.4 (net=%s, ppm=false)\n' "$network"
  "$bin/armv7-w64-mingw32-clang" --version | sed -n '1,2p'
} > "$stage/evidence/BUILD-INFO.txt"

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
