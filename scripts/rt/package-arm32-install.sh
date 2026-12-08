#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail
export LC_ALL=C

if [[ $# != 4 && $# != 5 && ! ( $# == 6 && $5 == --luajit ) ]]; then
  echo 'Usage: package-arm32-install.sh TOOLCHAIN BUILD CA_CERTIFICATES_DEB OUTPUT_ZIP [RT_RELEASE_ZIP | --luajit RUNTIME_DIR]' >&2
  exit 2
fi
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
bin=$(realpath "$1")/bin
build=$(realpath "$2")
ca_deb=$(realpath "$3")
output=$(realpath -m "$4")
fixture="$repo/tests/rt/install-smoke"
product='Pragtical WinRT'
display_name=$product
ai=0
jit=0
if [[ $# == 5 ]]; then
  release=$(realpath "$5")
  product='Pragtical RT'
  display_name=$product
  ai=1
elif [[ $# == 6 ]]; then
  luajit=$(realpath "$6")
  product='Pragtical WinRT LuaJIT'
  display_name='Pragtical'
  jit=1
fi
source_dir=$(python3 - "$build" "$jit" <<'PY'
import json
from pathlib import Path
import sys

info = Path(sys.argv[1], 'meson-info')
options = {o['name']: o['value'] for o in json.loads((info / 'intro-buildoptions.json').read_text())}
jit = sys.argv[2] == '1'
for name, value in {'jit': jit, 'net': True, 'ppm': True, 'renderer_backend': 'surface'}.items():
    if options.get(name) != value:
        raise SystemExit(f'Installer requires {name}={value}')
if jit and not options.get('use_system_lua'):
    raise SystemExit('LuaJIT installer requires the Windows RT Thumb-2 runtime')
print(json.loads((info / 'meson-info.json').read_text())['directories']['source'])
PY
)
[[ $source_dir == "$repo" ]]

mkdir -p "$(dirname "$output")"
work=$(mktemp -d "$(dirname "$output")/.rt-install.XXXXXX")
trap 'rm -rf -- "$work"' EXIT
stage="$work/stage"
payload="$stage/payload"
evidence="$stage/evidence"
meson install -C "$build" --no-rebuild --destdir "$payload"
# The installed launcher supplies a stable profile path outside the replaced app directory.
if [[ -d $payload/user ]]; then
  rm -r -- "$payload/user"
fi
# Static dependency headers and libraries are build inputs, not installed runtime files.
rm -rf -- "$payload/usr/local/include" "$payload/usr/local/lib"
mkdir -p "$payload/LICENSES" "$evidence/tests" "$stage/smoke-project"
cp "$repo/tests/rt/editor-smoke/"{sample,second}.txt "$stage/smoke-project/"
cp "$fixture/"{network,ppm}.lua "$evidence/tests/"
sed 's/$/\r/' "$fixture/Run-Install-Validation.cmd" > "$stage/Run-Install-Validation.cmd"
sed 's/$/\r/' "$fixture/README.txt" > "$stage/README-RT.txt"
printf '@echo off\r\nset "RT_PRODUCT=%s"\r\nset "RT_AI=%s"\r\n' "$product" "$ai" > "$stage/Validation-Profile.cmd"

read -r ca_version ca_digest ca_path < <(python3 - "$repo/docs/rt/sources.lock.json" <<'PY'
import json
from pathlib import Path
import sys

ca = json.loads(Path(sys.argv[1]).read_text())['ca_bundle']
print(ca['version'], ca['sha256'], ca['path_in_package'])
PY
)
printf '%s  %s\n' "$ca_digest" "$ca_deb" | sha256sum --check --status
dpkg-deb -x "$ca_deb" "$work/ca"
cat "$work/ca/$ca_path/"*.crt > "$payload/data/cacert.pem"
cp "$work/ca/usr/share/doc/ca-certificates/copyright" "$payload/LICENSES/cacert-Debian.txt"

if (( ai )); then
  # Use the Assistant edition already verified on Surface RT. Stage provider sources
  # from this branch so a portable release executable never enters the new package.
  printf '%s  %s\n' '432119b9cd81810fcc129dedc57868c309e40189b20e7bab99a60bdccf505f86' "$release" | sha256sum --check --status
  unzip -q "$release" 'data/plugins/assistant/*' -d "$payload"
  cp "$repo/tests/rt/openai-probe/rt_openai_probe.lua" "$payload/data/plugins/rt_openai.lua"
  cp "$repo/tests/rt/m5-smoke/rt_chatgpt_plan.lua" "$payload/data/plugins/rt_chatgpt.lua"
  cp "$repo/tests/rt/m6-smoke/rt_cursor_cloud.lua" "$payload/data/plugins/rt_cursor_cloud.lua"
  cp "$repo/tests/rt/openai-probe/openai-tls.lua" "$evidence/tests/"
fi

runtime='Lua 5.4'
if (( jit )); then
  runtime='LuaJIT 2.1 (ARM32 Thumb-2 validation candidate)'
  jit_fixture="$repo/tests/rt/luajit-smoke"
  mkdir -p "$evidence/luajit" "$payload/data/jit"
  cp "$luajit/share/luajit/jit/"*.lua "$payload/data/jit/"
  cp -R "$luajit/share/luajit/jit" "$evidence/luajit/"
  cp "$luajit/bin/luajit.exe" "$evidence/luajit/"
  cp "$luajit/share/luajit/LICENSE.txt" "$payload/LICENSES/LuaJIT.txt"
  cp -R "$repo/licenses/luajit-thumb2" "$payload/LICENSES/"
  cp "$luajit/share/luajit/Unicode-Wrappers.txt" "$payload/LICENSES/LuaJIT-Unicode-Wrappers.txt"
  cp "$jit_fixture/"{vm,ffi,trace}.lua "$evidence/luajit/"
  cp "$jit_fixture/editor.lua" "$evidence/tests/luajit.lua"
  sed 's/$/\r/' "$jit_fixture/Run-LuaJIT-Validation.cmd" > "$evidence/luajit/Run-LuaJIT-Validation.cmd"
  "$bin/armv7-w64-mingw32-clang" -std=c11 -O2 -Wall -Wextra -Werror -shared -static \
    -mcpu=cortex-a9 -mfpu=vfpv3-d16 -mthumb -D_WIN32_WINNT=0x0603 -DWINVER=0x0603 \
    -Wl,--major-os-version,6,--minor-os-version,3,--major-subsystem-version,6,--minor-subsystem-version,3 \
    "$jit_fixture/fixture.c" -o "$evidence/luajit/ffi-fixture.dll"
  for launcher in "$payload/pragtical.exe" "$payload/pragtical.com"; do
    "$bin/llvm-readobj" --coff-exports "$launcher" > "$evidence/${launcher##*/}.exports.txt"
    grep -Fq 'Name: system_get_time_ffi' "$evidence/${launcher##*/}.exports.txt"
  done
fi

cp "$repo/LICENSE" "$payload/LICENSES/Pragtical.txt"
cp "$bin/../LICENSE.TXT" "$payload/LICENSES/LLVM.txt"
cp "$bin"/../armv7-w64-mingw32/share/mingw32/COPYING*.txt "$payload/LICENSES/"
while read -r notice file; do
  cp "$repo/subprojects/$file" "$payload/LICENSES/$notice"
done <<'LICENSES'
SDL3.txt sdl3/LICENSE.txt
SDL3_image.txt SDL3_image-3.4.8/LICENSE.txt
SDL3_mixer.txt SDL3_mixer-3.2.4/LICENSE.txt
SDL3_net.txt SDL3_net-3.2.0/LICENSE.txt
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
libgit2.txt libgit2-1.9.7/COPYING
libzip.txt libzip-1.11.4/LICENSE
XZ.txt xz-5.8.4/COPYING
XZ-0BSD.txt xz-5.8.4/COPYING.0BSD
mbedtls.txt mbedtls-4.2.0/LICENSE
PPM.txt ppm/LICENSE
microtar.txt ppm/lib/microtar/LICENSE
LICENSES
sed -n '1,/^#define LUA_BITOP_VERSION/{/^#define LUA_BITOP_VERSION/d;p;}' \
  "$repo/src/compat/ljbitlib.c" > "$payload/LICENSES/BitOp.txt"

"$bin/armv7-w64-mingw32-windres" -I "$repo/resources/icons" \
  "$repo/resources/icons/icon.rc" "$work/setup-icon.o"
"$bin/armv7-w64-mingw32-clang" -std=c11 -O2 -Wall -Wextra -Werror \
  "-DPRODUCT_NAME=L\"$product\"" "-DDISPLAY_NAME=L\"$display_name\"" \
  -march=armv7-a -mthumb -D_WIN32_WINNT=0x0603 -DWINVER=0x0603 \
  -static -mwindows -municode -Wl,--major-os-version,6,--minor-os-version,3,--major-subsystem-version,6,--minor-subsystem-version,3 \
  "$repo/scripts/rt/install/setup.c" "$work/setup-icon.o" \
  -lole32 -luuid -lshell32 -luser32 -ladvapi32 -o "$stage/setup.exe"

ppm='data/plugins/plugin_manager/ppm.arm-windows.exe'
declare -A binaries=( [setup.exe]=GUI [payload/pragtical.exe]=GUI [payload/pragtical.com]=CUI [payload/$ppm]=CUI )
if (( jit )); then
  binaries[evidence/luajit/ffi-fixture.dll]=GUI
  binaries[evidence/luajit/luajit.exe]=CUI
fi
for file in "${!binaries[@]}"; do
  "$bin/llvm-strip" --strip-debug "$stage/$file"
  report="$evidence/${file##*/}.pe.txt"
  "$bin/llvm-readobj" --file-headers --coff-imports "$stage/$file" | sed "s|$stage/||g" > "$report"
  grep -Fq 'Machine: IMAGE_FILE_MACHINE_ARMNT (0x1C4)' "$report"
  grep -Fq 'Magic: 0x10B' "$report"
  grep -Fq 'MajorOperatingSystemVersion: 6' "$report"
  grep -Fq 'MinorOperatingSystemVersion: 3' "$report"
  grep -Fq 'MajorSubsystemVersion: 6' "$report"
  grep -Fq 'MinorSubsystemVersion: 3' "$report"
  grep -Fq "Subsystem: IMAGE_SUBSYSTEM_WINDOWS_${binaries[$file]}" "$report"
  if [[ $file == *.dll ]]; then
    grep -Fq 'IMAGE_FILE_DLL' "$report"
  fi
done
mapfile -t executables < <(find "$stage" -type f \( -iname '*.exe' -o -iname '*.com' -o -iname '*.dll' \) -printf '%P\n' | sort)
mapfile -t expected < <(printf '%s\n' "${!binaries[@]}" | sort)
[[ "${executables[*]}" == "${expected[*]}" ]]
test -f "$payload/data/core/http.lua"
test -f "$payload/data/core/websocket.lua"
test -f "$payload/data/plugins/plugin_manager/init.lua"
{
  printf 'Packaging commit: %s\n' "$(git -C "$repo" rev-parse HEAD)"
  sed -n 's/^VERSION = /Editor version: /p' "$payload/data/core/start.lua"
  printf 'Edition: %s\nRuntime: %s\nNetwork: enabled with verified TLS\nPPM: v2.0.0 (arm-windows)\n' "$product" "$runtime"
  if (( jit )); then
    printf 'LuaJIT source: %s\n' "$(cat "$luajit/share/luajit/SOURCE.txt")"
  fi
  printf 'Trust source: Debian ca-certificates %s\nTrust archive SHA-256: %s\n' "$ca_version" "$ca_digest"
} > "$evidence/BUILD-INFO.txt"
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
