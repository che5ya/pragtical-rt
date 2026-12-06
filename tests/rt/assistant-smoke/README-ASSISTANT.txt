Pragtical RT M3 - offline Assistant device test
==============================================

Extract this ZIP to a NEW writable directory. Use its own data/ and user/
directories. Move no files from an existing editor profile.

From Command Prompt in the new directory, run:

  start "" /wait pragtical.exe smoke-project

1. Press Ctrl+Alt+A. Confirm that an Assistant tab opens and the provider is
   RT Offline Smoke. Type a test sentence and press Ctrl+Enter.
2. Expect the reply "RT offline Assistant fixture passed." This response comes
   from a fixture inside the editor. No API key, network service, or helper
   process is required. No live AI provider is exercised.
3. Quit the editor, then run the same command again. Press Ctrl+Shift+P and
   select Assistant: List Conversations. Reopen the saved conversation and
   confirm that you can see your test sentence and the fixture's reply.

Optional automated check. From the same extracted directory:

  cd smoke-project
  ..\pragtical.com test ..\evidence\assistant-session.lua

Expect two passing tests. To check restart persistence without creating a new
conversation, run these commands after the first test process exits:

  set PRAGTICAL_RT_SMOKE_RESUME_ONLY=1
  ..\pragtical.com test ..\evidence\assistant-session.lua
  set PRAGTICAL_RT_SMOKE_RESUME_ONLY=

Expect one passing test.
If Assistant fails to open, send the exact error or any relevant lines from the
editor log (View > Log). The project persists fixture sessions inside .pragtical.
