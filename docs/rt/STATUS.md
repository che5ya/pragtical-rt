# Windows RT ARM32 port status

Scope is M0–M2 of the Surface RT project. The branch is based on upstream
[`169918da`](https://github.com/pragtical/pragtical/commit/169918da1eaf4977d6456066c72997107b727c89).
See [BUILD.md](BUILD.md) for the commands and [sources.lock.json](sources.lock.json)
for the pinned inputs.

## M0: Upstream baseline

- Checked the clean upstream `master` revision and the resolved Meson inputs
  against the lock manifest on a Linux x86-64 host. The upstream runner built
  the LuaJIT baseline and reported 1,465 passed, 0 failed, and 6 skipped across
  71 test files.

## M1: Win32 ARM32 ABI

- Built the console and GUI probes with LLVM-MinGW 20261202 MSVCRT. Both PE32
  ARMNT executables target NT 6.3. The subsystem, DLL imports, unwind metadata,
  and archive checksums were collected.
- Rebuilt probes match the previously device-tested binaries except for the
  COFF and debug-directory timestamps. The earlier Surface RT 1 run on Windows
  RT 8.1 passed five console checks, displayed the Korean GUI message, and
  exited with code 0 in both programs.
- `pragtical-winrt-arm32-win32-smoke.zip` SHA-256 is
  `614b804de1170e213b3c48dacd1fa9455e5c29e86126842ea520f1f011599409`.

## M2: Native editor

- Built and packaged the offline GUI and CLI from
  `bf436f68a12bd87c7a93e7442b0b8b2683fa88bf` with SDL3 surface, Lua 5.4, and the
  ARMv7 cross file. Both executables passed PE32 ARMNT and Windows 6.3 header
  checks. Verified the archive and its installed-file checksums using the
  downloaded copy. `pragtical-winrt-arm32-editor-smoke-r2.zip` SHA-256 is
  `8035823ca3b1692ea2843607f3f6b79e1dd000284cda617b3fe6ab9f1f82413e`.
- Ran the branch's Linux Lua 5.4 editor on an X11 virtual display. The editor
  presented a frame with two documents open, found two matches in two files,
  and saved and reopened UTF-8 text under a Korean filename.
- Fixed the native tokenizer's one-byte resume state and made existing tests
  compatible with Lua 5.4. The changed test fixtures passed on LuaJIT, and all
  61 tokenizer tests passed on Lua 5.4. Isolated Lua 5.4 runs across 70 files
  reported 1,426 passed, 1 failed, and 6 skipped. The workspace session-deletion
  test failed to open its confirmation dialog with both dummy video and X11.
  The polygon test file exceeded the isolated Lua 5.4 time limit and passed in
  the upstream LuaJIT suite.
- The earlier v3.16.0 build ran on Surface RT 1. It displayed the project tree
  and two tabs, handled Korean text entry and a Unicode filename through
  save and reopen, and found two project search matches. A device run of the
  package built from this branch is pending.

## 2026-12-07 ARM32 installer and PPM validation

- Added verified TLS and the Lua 5.4 build of the editor with `net=true` and
  `ppm=true`. The native per-user installer, both editor launchers, and
  `ppm.arm-windows.exe` linked as PE32 ARMNT targeting Windows 6.3.
- Linux passed the PPM local plugin search, install, upgrade and uninstall
  check plus an HTTPS download against a loopback TLS fixture with a trusted
  certificate. The editor passed six loopback TLS checks. Surface RT
  installation, Start menu and uninstall behavior, and public HTTPS remain
  device checks.
- `pragtical-winrt-arm32-install-validation.zip` SHA-256 is
  `4201dd080c0edce58620fae9ce02a8d9bdb45cb1e879fc8fb3fda5cf85966b8b`. Verified the
  download copy, PE headers and internal hashes. Run
  `Run-Install-Validation.cmd` for one report.
- The LuaJIT build stops at the Windows ARM32 ABI check. The pinned Windows
  PE/COFF VM generator lacks a 32-bit ARM backend. See the build details and
  remaining work in [INSTALL.md](INSTALL.md).
