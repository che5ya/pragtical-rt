Pragtical RT M5 ChatGPT plan validation
======================================

Extract to a fresh writable folder on the Surface RT. Run
Run-M5-Validation.cmd. If the automatic tests pass, it opens the editor.

1. Press Ctrl+Shift+P and choose ChatGPT Plan: Continue with ChatGPT.
   Complete account selection, registration and consent in the system
   browser on the Surface RT. Return to Pragtical after the callback.
2. Choose an account model and send a short greeting in the new Assistant
   conversation. It should be labeled OpenAI (ChatGPT plan).
3. Use ChatGPT Plan: Sign Out. Close the editor and share m5-validation.txt.
   The report contains test outcomes and status codes. Share that file only.

The preview supports text conversation. Account credentials are protected
with Windows DPAPI. Plan usage depends on the selected ChatGPT account
and the granted permission. The OpenAI API-key profile is also available.

The automatic tests use synthetic tokens and a local callback. The live
browser sign-in uses auth.openai.com and the plan prompt uses
api.openai.com. Both require a working connection and supported system
browser on the Surface RT.
