# Building Pragtical for Windows RT 8.1 ARM32

The target is the first-generation Surface RT with Windows RT 8.1 (NT 6.3)
configured to run third-party ARM32 desktop applications. The offline editor
uses the SDL3 surface renderer and Lua 5.4. Both the GUI and the command-line
launcher are built as portable ARM32 applications.

## M0: Upstream baseline

[sources.lock.json](sources.lock.json) records the baseline revision, toolchain
digest, resolved dependency versions, and license notes. For comparison on a
Linux x86-64 host, create a detached worktree at the recorded upstream commit.
Use Bash, Python 3.11 or newer, Git, Meson, Ninja, CMake, GCC and G++, pkg-config,
and the SDL3 desktop build dependencies described in the project build guide.

```sh
port_source=$PWD
baseline=$(mktemp -d)
base=$(python3 -c 'import json; print(json.load(open("docs/rt/sources.lock.json"))["pragtical"]["commit"])')
git worktree add --detach "$baseline/source" "$base"
cd "$baseline/source"
meson setup build --wrap-mode=forcefallback --buildtype=debugoptimized -Dportable=true
python3 "$port_source/scripts/rt/verify-baseline.py" "$PWD"
SDL_VIDEO_DRIVER=dummy SDL_AUDIO_DRIVER=dummy ./scripts/run-local build test scripts/lua/tests
```

If a Meson wrap tracks a moving branch, check out its `resolved_commit` from the
manifest in the resolved subproject before building. The verifier also checks
downloaded archives and upstream Meson overlay files. In a container whose PID 1
does not reap child processes, run the tests through `tini -s --`. The upstream
runner uses an ordinary executable layout so startup tests can set their own
`PRAGTICAL_USERDIR` in child processes.

## M1: Win32 ABI probes

From the port checkout, use Bash, Python 3, curl, tar with xz support, sha256sum,
and zip/unzip. The bootstrap script verifies the LLVM-MinGW MSVCRT archive.

```sh
toolchain=$(scripts/rt/bootstrap-toolchain.sh)
scripts/rt/build-smoke.sh "$toolchain"
unzip -t build-rt-smoke/pragtical-rt-win32-smoke.zip
```

The [probe instructions](../../tests/rt/smoke/README.md) cover the console and
GUI runs on the device. The package includes static imports, unwind metadata,
and checksums for the two executables.

## M2: Cross-build and package the editor

Run this from the same port checkout with Linux-only compiler and dependency
search flags cleared for the cross-build. `opus:rtcd=disabled` disables Opus
runtime CPU detection for this toolchain. The decoder is included.

```sh
export PATH="$toolchain/bin:$PATH"
unset CFLAGS CXXFLAGS LDFLAGS PKG_CONFIG_PATH CMAKE_PREFIX_PATH
meson setup build-rt --cross-file toolchains/windows-rt-armv7.ini \
  --wrap-mode=forcefallback --buildtype=debugoptimized \
  -Dportable=true -Djit=false -Drenderer_backend=surface -Dnet=false -Dppm=false \
  -Dopus:rtcd=disabled
meson compile -C build-rt
scripts/rt/package-editor-smoke.sh "$toolchain" build-rt \
  build-rt-smoke/pragtical-winrt-arm32-editor-smoke.zip
```

The packager checks the PE32 ARMNT headers, Windows 6.3 target, executable
subsystems, and portable layout. It includes dependency notices, build
provenance, and checksums. Extract the ZIP to a new writable folder and follow
[`README-RT.txt`](../../tests/rt/editor-smoke/README-RT.txt) on the device.
Record the result and the package digest in [STATUS.md](STATUS.md).
