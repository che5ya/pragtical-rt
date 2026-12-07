Pragtical RT M2 - offline editor device test
===========================================

Use the same Surface RT with Windows RT 8.1 that passed the Win32 smoke test.
Extract this ZIP into a new writable directory. Keep data/ and user/ beside
pragtical.exe. The portable profile writes to user/. This build supports local
editing only. It uses the SDL surface renderer and Lua 5.4.

From Command Prompt in the extracted directory:

  pragtical.com --version > version.log 2>&1
  echo %ERRORLEVEL%
  type version.log
  start "" /wait pragtical.exe smoke-project
  echo %ERRORLEVEL%

Expect a version line and exit code 0. The GUI command returns after the editor
closes. evidence/BUILD-INFO.txt records the source commit for this ZIP.

1. Confirm that the GUI opens and the project tree shows smoke-project.
2. Open sample.txt. Confirm that the Korean line renders legibly.
3. Type Korean using the Windows IME if available. Use Save As to give the copy
   a Korean filename such as hangul-save with the word for Hangul typed in Korean.
   Close the tab and reopen the copy from the tree. Check the text and filename.
4. Open second.txt in another tab. Use the command palette to run project search
   for RT_SMOKE_FIND. The original fixture contains the token in two files.
   If the copy from step 3 kept the token, expect an additional match in that file.
5. Close the editor and record the exit code. Restart it and check that the saved
   copy still opens. Repeat with Wi-Fi disabled if practical.

Report where the checks stopped, the exact error dialog, and version.log if
version or startup fails. If the GUI fails without an error dialog, try
pragtical.com smoke-project > startup.log 2>&1 and report startup.log and the
exit code. The reports under evidence/ were produced on the build host.
