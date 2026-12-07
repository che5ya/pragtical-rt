Pragtical Windows RT 8.1 ARM32 combined validation

1. Extract the entire ZIP into a new, writable directory on the Surface RT.
2. Run Run-Install-Validation.cmd in the top-level directory once.
3. When the LuaJIT editor opens, open sample.txt and second.txt, search for
   RT_SMOKE_FIND, type a Korean line, save under a Korean filename and
   reopen it, and open the Plugin Manager. Close the editor and answer Y
   if all manual checks passed, or N otherwise.
4. Wait for the automatic Lua 5.4 comparison. Keep the top-level
   winrt-install-validation.txt file. It contains both results.

The LuaJIT run adds VM, FFI and JIT checks. Both editions test the installer,
reinstall, HTTPS, PPM and removal in separate Validation profiles. Only the
LuaJIT run asks for GUI interaction. The Lua 5.4 comparison runs even if the
LuaJIT validation reports a failure. The two HTTPS checks in each edition
download small public files and do not need accounts or API keys.
