# Windows RT 8.1 ARM32 Installer Validation

This build targets Surface RT devices configured to run third-party ARM32
desktop applications. It includes the Lua 5.4 editor, built-in HTTP and
WebSocket support, and a separate ARM32 PPM 2.0.0 executable. The installer
installs the editor for the current Windows user with standard user privileges.

## Build the validation ZIP

The build requires LLVM-MinGW with MSVCRT for Windows RT, Python 3, Meson,
Ninja, `dpkg-deb`, `zip`, and `unzip`. The packager builds the CA bundle from
the Mozilla certificates in the Debian `ca-certificates` package pinned in
`sources.lock.json`.

```sh
toolchain=$(scripts/rt/bootstrap-toolchain.sh)
export PATH="$toolchain/bin:$PATH"
unset CFLAGS CXXFLAGS LDFLAGS PKG_CONFIG_PATH CMAKE_PREFIX_PATH
meson setup build-install-rt --cross-file toolchains/windows-rt-armv7.ini \
  --wrap-mode=forcefallback --buildtype=debugoptimized \
  -Dportable=true -Djit=false -Drenderer_backend=surface -Dnet=true -Dppm=true \
  -Dopus:rtcd=disabled
meson compile -C build-install-rt
scripts/rt/package-arm32-install.sh "$toolchain" build-install-rt \
  /path/to/ca-certificates_20250419+deb13u1_all.deb \
  build-rt-smoke/pragtical-winrt-arm32-install-validation.zip
```

On `rt-port`, pass the verified `pragtical-rt-3.16.0.1-winrt81-arm32.zip` as
the final argument. The packager takes the pinned Assistant plugin from that
ZIP and the fork's OpenAI, ChatGPT, and Cursor providers from the current
working tree.

Extract `setup.exe` and `payload` from each ZIP into the same folder. Run
`setup.exe` for a normal installation. `Run-Install-Validation.cmd` installs
a separate validation copy. The regular Windows RT LuaJIT installation
displays `Pragtical` and the upstream icon on the Start screen and in Control
Panel. It uses the existing user profile path. A fresh profile and the
bundled project are sufficient for the compatibility checks.

The installer stages the application files before replacing the previous app
directory. The user profile lives in a separate directory. Uninstall removes
the application files, Start screen shortcut, and Control Panel entry while
preserving the user profile and maintenance utility. The validation script
checks that a marker file survives reinstall and removal. The editor and PPM
access public files over HTTPS. The script uses the bundled local plugin to
check PPM search, installation, updates, and removal. It writes the results to
`winrt-install-validation.txt`.

## Build the LuaJIT installer candidate

The LuaJIT installer candidate includes a Thumb-2 VM, FFI, and JIT for Windows
RT. The build pins LuaJIT to `b82d612fe6d4d9901e63cb9fb9d7ddd201b03180`. The patch
adapts Jernej Turnsek's NuttX Thumb-2 backend to that revision and adds Windows
ARM32 COFF assembly, ARMv7 VFP instructions, and FFI callbacks. The build also
enables the Lua 5.2 compatibility settings and Windows UTF-8 wrappers used by
Pragtical.
[Pinned LuaJIT source](https://github.com/LuaJIT/LuaJIT/tree/b82d612fe6d4d9901e63cb9fb9d7ddd201b03180)
· [NuttX port source](https://github.com/apache/nuttx-apps/pull/1658)

The LuaJIT VM generator must calculate the same 32-bit structure offsets as
the target. The commands below build the generator for Linux ARM hard-float
and run it on an emulated Cortex-A9 with QEMU. In addition to LLVM-MinGW, this
requires GNU Make, a Linux C compiler, `arm-linux-gnueabihf-gcc`, `qemu-arm`, and
the ARM hard-float library path. You can pass Meson's `subprojects/luajit`
checkout as the second argument if it contains the pinned revision.

```sh
toolchain=$(scripts/rt/bootstrap-toolchain.sh)
git clone --branch v2.1 https://github.com/LuaJIT/LuaJIT /path/to/luajit
scripts/rt/build-luajit-thumb.sh "$toolchain" /path/to/luajit \
  arm-linux-gnueabihf-gcc qemu-arm /usr/arm-linux-gnueabihf build-luajit-rt

export PATH="$toolchain/bin:$PATH"
unset CFLAGS CXXFLAGS LDFLAGS PKG_CONFIG_PATH CMAKE_PREFIX_PATH
meson setup build-install-rt-jit --cross-file toolchains/windows-rt-armv7.ini \
  --cross-file build-luajit-rt/meson.ini --wrap-mode=forcefallback \
  --buildtype=debugoptimized -Dportable=true -Djit=true -Duse_system_lua=true \
  -Drenderer_backend=surface -Dnet=true -Dppm=true -Dopus:rtcd=disabled
meson compile -C build-install-rt-jit
scripts/rt/package-arm32-install.sh "$toolchain" build-install-rt-jit \
  /path/to/ca-certificates_20250419+deb13u1_all.deb \
  build-rt-smoke/pragtical-winrt-arm32-luajit-validation.zip --luajit build-luajit-rt
```

On Surface RT, run `Run-Install-Validation.cmd` from the candidate ZIP once.
The script checks the standalone LuaJIT VM, Korean filenames, FFI arguments,
return values and callbacks, and JIT loops and branches. It then checks the
editor and PPM. Confirm Korean text input and search in the editor, then close
it to let the script test removal. The script collects the results in
`winrt-install-validation.txt`. The LuaJIT and Lua 5.4 copies use separate app
names and profiles.

The Windows ARM32 editor starts in LuaJIT interpreter mode with FFI available.
The validation script also runs the editor's HTTPS check with native JIT
enabled. On Surface RT, r4 passed the editor checks in its default mode and
both HTTPS checks.

This candidate disables native exception unwinding on Windows ARM and the
LuaJIT profiler. Lua `pcall` and coroutines were verified separately. See the
status document for Surface RT results and feature coverage. [STATUS.md](STATUS.md)

## Validate both runtimes on Surface RT

Use the following command to combine the two validation ZIPs. The editor
binaries, runtime, and PPM for each edition come from its input ZIP.

```sh
scripts/rt/package-combined-validation.sh \
  build-rt-smoke/pragtical-winrt-arm32-luajit-validation.zip \
  build-rt-smoke/pragtical-winrt-arm32-install-validation.zip \
  build-rt-smoke/pragtical-winrt-arm32-combined-validation.zip
```

On Surface RT, extract the entire combined ZIP and run the top-level
`Run-Install-Validation.cmd`. Check Korean text input, saving, search, and
Plugin Manager once in the LuaJIT editor. The script then automatically checks
Lua 5.4 installation, HTTPS, PPM, and removal. It runs the Lua 5.4 comparison
even if a LuaJIT check fails and writes both results to the top-level
`winrt-install-validation.txt`.

## Package a verified LuaJIT build for distribution

Use the exact LuaJIT validation ZIP tested on Surface RT. Replace
`REPLACE_WITH_THE_VERIFIED_SHA256` with the recorded SHA-256 of that ZIP.
The packager verifies the input and writes a `.sha256` file next to each
output ZIP.

```sh
validation_zip=build-rt-smoke/pragtical-winrt-arm32-luajit-validation.zip
expected_sha256='REPLACE_WITH_THE_VERIFIED_SHA256'

scripts/rt/package-winrt-release.sh "$validation_zip" "$expected_sha256" \
  build-rt-smoke/pragtical-winrt-arm32.zip
scripts/rt/package-winrt-release.sh "$validation_zip" "$expected_sha256" \
  build-rt-smoke/pragtical-winrt-arm32-portable.zip --portable
```

Published release notes and checksums are available on GitHub. [Latest release](https://github.com/che5ya/pragtical-rt/releases/latest)
