# Windows RT ARM32 port status

The branch covers M0–M2 of the Surface RT project and the subsequent LuaJIT
and PPM installer work. It is based on upstream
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
  PE/COFF VM generator lacks a 32-bit ARM backend. The Thumb-2 candidate below
  adds a COFF assembly build path.

## 2026-12-07 ARM32 LuaJIT and FFI candidate

- Forward-ported the NuttX Thumb-2 backend to the pinned LuaJIT source
  `b82d612fe6d4d9901e63cb9fb9d7ddd201b03180`. Built the Windows ARM32 interpreter,
  hard-float FFI, callback stubs, and native trace generator with the same
  LLVM-MinGW MSVCRT baseline. Pragtical `3.16.0-jit (git-5ded6472)` links the
  runtime with Lua 5.2 compatibility and the Windows Unicode I/O wrappers.
  Build commands and remaining runtime limitations are in [INSTALL.md](INSTALL.md).
- On QEMU Cortex-A9 under Linux, passed VM, coroutine, protected call, Unicode
  file, FFI, and native linked-trace checks. On Wine ARM32 under QEMU Cortex-A9,
  ran the Windows validation batch and got exit 0 from the VM, FFI and JIT
  stages. The Windows Pragtical CLI reported the expected build version and
  passed the editor's Win32 FFI export test. In three final repeats with fresh
  profiles, two passed and one hit QEMU's ARM Thumb PC alignment assertion.
- Wine's installer run failed because its ShellLink COM class was missing.
  The combined HTTPS and PPM tests did not complete in Wine. The HTTPS fixture
  returned an error with Lua 5.4 and with LuaJIT running as an interpreter. QEMU aborted on
  its ARM Thumb PC alignment assertion during separate JIT-enabled HTTPS and
  PPM checks. The candidate still needs its full installation, GUI, HTTPS, PPM
  and uninstall run on Surface RT.
- Both archives target Windows 6.3 PE32 ARMNT. Run
  `Run-Install-Validation.cmd` to collect the results in one
  `winrt-install-validation.txt` file. The fixture now resolves bundled PPM
  without starting the GUI plugin and uses Windows path separators for its
  temporary directories.
  - `pragtical-winrt-arm32-luajit-validation.zip` SHA-256
    `142907fb142f23fd2ed997dd5eee4a228b17819308e8613b6cf34063269fb67e`.
  - `pragtical-winrt-arm32-install-validation-r2.zip` SHA-256
    `1e95edefe8a69edc0a179d86662187ebff158d5763f5e7c1caf243bd2e8b76cd`.

## 2026-12-07 Combined Surface RT validation

- Packaged the two validation editions with their original ARM32 executables
  and a shared runner. Run the top-level `Run-Install-Validation.cmd` once. It
  asks for manual checks in the LuaJIT editor and runs the Lua 5.4 comparison
  without opening a second editor. Both editions write to the top-level
  `winrt-install-validation.txt`.
- The installer remains a physical-device check. Wine ran the standalone
  LuaJIT stages successfully, hit its existing installer limitation, and
  continued to the Lua 5.4 comparison. The combined report included both exit
  statuses. Verified both packaged editions against the input archives and
  checked the manifest after downloading the combined ZIP.
- `pragtical-winrt-arm32-combined-validation.zip` SHA-256
  `ed38df0c389705dfb2e8d8d4b3194d759db645eeadff79136ef6ad94a4f0b711`.
- Rebuilt the combined download after the Cloud preview returned 503.
  The rebuilt archive has the same per-file manifest. Verified HTTP delivery
  on the configured port, archive integrity and all extracted file checksums.
  `pragtical-winrt-arm32-combined-validation-r2.zip` SHA-256
  `375c13c8b952fd2c93407d0fc23ada8a2772eeb1f3b561751634af47be7b2f72`.

## Surface RT device results for combined validation r2

- The submitted report identifies Windows RT 8.1 (6.3.9600) on ARM. Both
  editions passed per-user installation, reinstall with profile preservation,
  and removal with profile preservation.
- LuaJIT's standalone VM, Korean filename I/O, FFI calls and callback, and JIT
  traces all passed. The LuaJIT editor GUI exited with `-1073741819`
  (`0xC0000005`, access violation) before manual validation could be completed.
  The LuaJIT editor's version and automated test commands printed no results.
  The r2 runner did not log those commands' individual exit codes.
- Lua 5.4 passed the editor's verified HTTPS test and both PPM tests. The
  comparison did not start a GUI. Lua 5.4 finished with exit 0 and LuaJIT
  finished with exit 1, making the combined result exit 1.
- The updated runner records every editor command's exit code, treats
  negative Windows exception codes as failures, and skips the manual prompt
  when the GUI already returned a failure. On failure it also queries recent
  Windows Application Error events for Pragtical.

## LuaJIT editor validation r3

- Kept the C event and timer bindings in the Windows ARM32 LuaJIT editor.
  Compared the original and alternate bindings in Wine under Cortex-A9 QEMU.
  Reverting the bindings let failing HTTPS and PPM tests report their errors
  in one run. A separate HTTPS attempt still hit QEMU's ARM Thumb assertion.
  The exact Surface RT faulting instruction has not been identified.
- The downloaded r3 archive passed the standalone VM, FFI and JIT batch and
  the editor FFI test in Wine. With SDL's dummy display, the editor drew a
  frame, opened the Korean sample and exited with code 0 while JIT was
  enabled. Windows RT GUI, HTTPS and PPM remain device checks for LuaJIT.
- `pragtical-winrt-arm32-luajit-validation-r3.zip` SHA-256
  `3b7922e1f49d6d84849daa0f733b2fef13329e35bea4ad9c42731485ab30f6b6`.

## Surface RT device results for LuaJIT validation r3

- Surface RT passed the standalone LuaJIT VM, FFI and native trace checks,
  as well as editor version, its in-process FFI test, both PPM tests, and the
  installer, reinstall and removal checks.
- The editor's HTTPS test and GUI each exited with `-1073741819`
  (`0xC0000005`). No matching Windows Application Error event was returned.
  PPM completed its own verified HTTPS request successfully on the same device.
- The Windows ARM32 editor now starts its LuaJIT states in interpreter mode.
  FFI remains available. The validation runner separately repeats the editor
  HTTPS test with native trace compilation enabled. A validation-only
  access-violation logger records the faulting image or memory region and
  instruction address directly in the report.

## LuaJIT editor validation r4

- Rebuilt both ARM32 launchers and verified the downloaded archive. In Wine
  under Cortex-A9 QEMU, standalone VM, FFI and native trace checks passed.
  The editor and a worker passed their FFI checks in both interpreter and
  native trace modes. Verified loopback HTTPS also passed in both modes.
  The SDL dummy display rendered a first editor frame and opened the Korean
  sample in interpreter mode.
- An ARM32 probe confirmed that the new logger records the module, relative
  offset and instruction address for a deliberately raised access violation.
  The fallback editor and native-JIT HTTPS comparison still need a Surface RT
  run against the actual driver and public endpoint.
- `pragtical-winrt-arm32-luajit-validation-r4.zip` SHA-256
  `95516627111d8a44b29892fb06e8e64951d764c623a4b7251431985143c021be`.

## Surface RT device results for LuaJIT validation r4

- The submitted Windows RT 8.1 ARM32 report for
  `3.16.0-jit (git-d9d03026)` finished with `Validation exit: 0`.
  Installation, reinstall with profile preservation and removal with profile
  preservation all passed.
- Standalone VM, Korean filename I/O, FFI calls and callback, and native JIT
  traces passed. In the editor's default LuaJIT interpreter mode, its FFI
  export test, verified public HTTPS and both PPM tests passed. The GUI exited
  with code 0 and the device operator confirmed the manual editor checks.
- The separate editor HTTPS comparison with native JIT enabled also passed.
  The device-validated GUI configuration starts in interpreter mode with FFI
  available. The earlier access violation did not recur during this run, so
  its faulting instruction is still undetermined.

## Optional Assistant via Plugin Manager

- The official Pragtical plugin catalog lists Assistant 0.2.1 for editor
  versions 3.15.0 and newer. Installed it into an isolated profile with PPM
  from the official catalog. The installed plugin loaded and built an OpenAI
  Responses API request in the r4 Windows ARM32 editor under Wine and QEMU.
  This test used no credentials and sent no request to OpenAI.
- Stock Assistant's OpenAI provider uses an API key and sends sampling
  parameters by default. The fork's ChatGPT subscription sign-in and
  provider compatibility changes are specific to the Assistant edition.
  [Plugin catalog](https://github.com/pragtical/plugins/blob/master/manifest.json)
  · [Assistant](https://github.com/pragtical/assistant)

## Release baseline and 3.16.0.2 verification

- On 2026-12-07, upstream `pragtical/pragtical:master` was verified at
  `169918da`. Fast-forwarded the fork's `master` from `91f814cc` to that
  revision. The release branch and the r4 build commit already include
  `169918da`.
- Starting with the next release, `upstream/winrt-arm32` supplies the
  Windows RT installer and editor. Assistant is available separately through
  Plugin Manager.
- The fork's inherited `Build Rolling` workflow is disabled. The `master`
  sync triggered a rolling prerelease, so its run was cancelled and the
  prerelease was moved to draft. [Workflow run](https://github.com/che5ya/pragtical-rt/actions/runs/47840094885)
- Candidate `pragtical-rt-3.16.0.2-winrt81-arm32.zip` contains the exact r4
  `setup.exe` and `payload/` bytes exercised on Surface RT. The packaging
  command verifies the approved archive and its internal file hashes. The
  release ZIP adds installation instructions and retains r4 build provenance.
- Verified the release ZIP, all contained hashes, and a byte-for-byte match of
  its installer and full payload against r4. The installer, both launchers,
  and PPM were confirmed as ARMv7 PE32 executables targeting Windows 6.3.
  Release ZIP SHA-256 is
  `07c729c2b174b34a8bb197727c4e0c79354dec6cae8b61748e98fa428a4fc447`.
- The device operator confirmed normal installation with `setup.exe` and a
  successful editor launch from the Start screen on Surface RT. This completes
  the device check for the regular installation profile. See the release notes
  for the package and installation instructions.
  [Pragtical RT 3.16.0.2](https://github.com/che5ya/pragtical-rt/releases/tag/rt-3.16.0.2)
- On 2026-12-08 (KST), the operator's PowerShell SHA-256 for the downloaded ZIP
  matched the release candidate.
- `pragtical-rt-3.16.0.2-winrt81-arm32-portable.zip` contains the same editor,
  ARM32 PPM and runtime files as the installer. Its launcher passes the bundled
  CA path to Plugin Manager. Under Wine on Cortex-A9 QEMU, the extracted editor
  loaded LuaJIT FFI, found the bundled CA and wrote a file in its adjacent
  `user` profile. The portable ZIP SHA-256 is
  `a6033823db544758bf5eb8b8eb3492442f8ed4ce59627a861a03f9bded46f979`.
- Published `rt-3.16.0.2` from `upstream/winrt-arm32` commit `498666fe` on
  2026-12-08 (KST). The direct asset endpoint returned HTTP 401, so the fork's
  release asset workflow verified and attached both ZIPs and their SHA-256
  files. Downloaded all four assets from the public release and confirmed
  both ZIP checksums and byte equality with the staged files.
  [Release](https://github.com/che5ya/pragtical-rt/releases/tag/rt-3.16.0.2)
  · [Workflow run](https://github.com/che5ya/pragtical-rt/actions/runs/47851282536)

## 3.16.0.3 branding and portable startup

- The LuaJIT installer's Start screen shortcut and Control Panel entry display
  `Pragtical`. Setup and its maintenance launcher embed the upstream icon, and
  the shortcut and uninstall entry use that resource. The installed profile and
  registry key retain the existing product identifier. Upgrade removes the old
  shortcut when its target matches this installation.
- The portable archive opens through `pragtical.exe`. Pragtical passes the
  bundled certificate path to PPM on Windows ARM32 when no certificate override
  is set, and stores its settings next to the executable in `user`.
- Cross-compiled and packaged both candidates from `2904562c`. Verified the
  setup icon resource, both archive checksums, and direct portable GUI startup
  with certificate inheritance into a child process under Wine and QEMU.
  After registering Wine's ShellLink class in an isolated prefix, the native
  setup validation install and removal passed. A test harness that accepts the
  installer confirmation automatically verified the old-to-new upgrade,
  shortcut name and icon location, uninstall metadata, profile preservation,
  reinstall and removal. QEMU emitted Thumb PC alignment diagnostics during
  that run. The device operator subsequently confirmed the corrected 3.16.0.3
  build worked on Surface RT.
- Installer ZIP SHA-256
  `7b239e4751ee90ae41ec28ba9c19eabf2ad6fc9b29a77f10f19ff9c9423273e7`.
  Portable ZIP SHA-256
  `5fee3bcd37ab4ba389b5a08dc6bb9d800beadc25697ad58800257597e4309436`.
- Published `rt-3.16.0.3` from `upstream/winrt-arm32` commit `3b694ed0`.
  Downloaded both ZIPs and their checksum files from the public release,
  verified both SHA-256 checksums and matched all four assets byte for byte
  against the verified files. [Release](https://github.com/che5ya/pragtical-rt/releases/tag/rt-3.16.0.3)
  · [Workflow run](https://github.com/che5ya/pragtical-rt/actions/runs/47855980583)

## Next maintenance task

Apply the next version update on `upstream/winrt-arm32`.

## LuaJIT Thumb-2 attribution

The published 3.16.0.2 and 3.16.0.3 installers bundled LuaJIT's upstream
license and the Unicode wrapper notice. The packaging scripts now also
include the Thumb-2 author's attribution, the applicable MIT notice, and the
Apache license and NuttX NOTICE for the imported contribution. Verified the
notice files in newly generated validation, installer, and portable ZIPs.
[Third-party notices](../../licenses/luajit-thumb2/PORT-NOTICE.txt)
