Pragtical RT M4 validation
=========================

Extract the ZIP into a fresh local folder on the Surface RT and run
Run-M4-Validation.cmd once. No Python, PowerShell, or extra downloads are
required. The script runs the automatic assertions, opens the editor for
one live OpenAI test, and collects the results in m4-validation.txt.

When Pragtical opens, use Ctrl+Shift+P and select RT OpenAI: Enter Session
Key. Enter your OpenAI API key in the masked field. Use Ctrl+Alt+A, then
Ctrl+M to select gpt-5.6-luna with API default reasoning. Send this once:

  Use edit_rt_smoke_pair with state reviewed. Afterward, explain the
  result in eight short Korean sentences.

Review the diff for m4-a.txt and m4-b.txt, then choose Allow. While the
reply is streaming, try typing in an untitled tab if you can catch it.
Close the editor and answer the console's UI question. Share the generated
m4-validation.txt. It contains test statuses, with no API key or chat text.

The script tests the bundled fixture pair. It covers approval and denial,
cancellation, conflicts, rollback and the transport failure cases via a
mix of automatic assertions and one live approved edit. The HTTP error
and connection interruption assertions use fixtures. The HTTPS check
makes an unauthenticated request, and the live prompt uses your OpenAI
API project. ChatGPT login, Cursor, Codex and release soak testing are
separate milestones. Use a fresh extraction to repeat the live edit.
