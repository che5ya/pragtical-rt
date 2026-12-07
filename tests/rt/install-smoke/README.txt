Pragtical Windows RT 8.1 ARM32 installer validation

1. Extract the entire ZIP to a new directory on the Surface RT.
2. Run Run-Install-Validation.cmd once. It installs a separate Validation
   copy under LocalAppData, checks reinstall and user profile preservation,
   then tests the packaged PPM and the editor's HTTPS connection.
3. When the editor opens, open sample.txt and second.txt. Search for
   RT_SMOKE_FIND. Type a Korean line, save under a Korean filename and
   reopen it. Open the Plugin Manager and close the editor when finished.
   The OpenAI edition also asks for one Assistant reply if you have access.
   Enter credentials only in the app. The report records your Y/N/S result.
4. Keep winrt-install-validation.txt. The runner removes the validation app
   and keeps the validation profile. setup.exe by itself uses the normal
   per-user install path and adds a Start menu and uninstall entry.

The Windows RT device needs support for third-party ARM32 desktop apps.
See evidence/BUILD-INFO.txt for the editor runtime. The LuaJIT candidate
also checks the VM, FFI and JIT with bundled fixtures before installation.
Its editor uses the LuaJIT interpreter and FFI for the main run. The runner
then repeats only the editor HTTPS check with native trace compilation
enabled and records its separate exit code and any access violation.
The network checks download small public files. The local PPM fixture
checks work offline. Do not run the installer or validator as administrator.
