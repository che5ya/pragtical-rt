# Pragtical RT Win32 probe

Device gate: Surface RT 1 with Windows RT 8.1 (NT 6.3) and an already configured
environment that permits these native ARM32 desktop binaries. This ZIP contains
two smoke executables. Run them without elevation from an extracted directory
on the device.

1. Verify `console.exe` and `gui.exe` against `SHA256SUMS.txt` before transferring.
2. Open Command Prompt in the extracted directory. Run `console.exe > console-log.txt 2>&1`
   on its own line, then `echo %ERRORLEVEL%`. Expect five PASS lines and code 0.
3. Run `start /wait "" gui.exe`, then `echo %ERRORLEVEL%`. Expect a message box
   with Korean text and code 0 after dismissing it.
4. Repeat after closing both. Record device model, OS version, all checks,
   exit codes, and exact loader errors if either program fails.

The probes test nonlocal C error recovery, thread callbacks, a Unicode temporary
file, a loopback-only socket bind, and a system DLL export lookup. The GUI probe
also verifies Unicode message display. Neither executable makes external
network requests. These results do not establish SDL3, Lua, TLS, or editor
compatibility. The PE import reports and disassembly are host-side evidence.
