Pragtical RT M4 - OpenAI connection test
=======================================

Use a NEW writable folder on the Surface RT. Keep data/ and user/ beside
pragtical.exe. Check the device clock and internet connectivity. This test
package includes Mozilla roots from a verified Debian CA package.

From Command Prompt in the extracted directory, first run:

  pragtical.com test evidence\openai-tls.lua

Expect 1 passed. This read-only request sends no key and expects HTTP 401
from api.openai.com after a verified TLS connection. If it fails, stop here
and report the error. Do not bypass certificate checks.

After it passes, optionally run a short paid API inference with your own
restricted OpenAI API key and project budget. ChatGPT subscription access
does not provide this API key.

  start "" /wait pragtical.exe smoke-project

1. Press Ctrl+Shift+P and choose RT OpenAI: Enter Session Key. Enter the key
   into the masked field and click Use for this session. The key is kept in
   memory and is cleared when the editor exits. Do not enter it in chat or
   any persistent Settings field.
2. Press Ctrl+Alt+A and then Ctrl+M. Choose a model from the current API
   account's model list. The list omits recognizable non-chat models. Leave
   Reasoning on API default unless you know the chosen model accepts the
   selected effort. Sampling uses the model's API defaults. The model and
   reasoning setting are saved for that conversation.
3. In the OpenAI panel enter a small non-sensitive prompt,
   for example: Reply with a one-line greeting in Korean. Press Ctrl+Enter.
4. Check whether a reply appears. Report only the result or error message.
   The provider uses the OpenAI Responses API.
5. Close the editor or use RT OpenAI: Clear Session Key for later requests.

Project read verification
-------------------------

Start Pragtical with the bundled smoke-project as shown above. Open a fresh
Assistant session, choose gpt-5.6-luna (API default) and send:

  Use read_rt_smoke_sample to read sample.txt and reply with its last line only.

The Approve tool dialog should show read_rt_smoke_sample and sample.txt.
Choose Allow to share the public fixture with OpenAI. Expect RT_SMOKE_FIND.
Send the same prompt in a fresh session and choose Deny to exercise rejection.
The tool activity should show a denial; report that status rather than the
model's wording. Start fresh so the previous result is absent from history.

The probe only exposes one read tool in the bundled smoke-project. The tool
checks the file against the original fixture bytes before returning them.
It requires approval for each call and is unavailable in Autopilot.
File edits and command execution are disabled for this OpenAI profile.
When OpenAI returns a reasoning item with a tool call, the probe sends that
item alongside the call and its result. The encrypted reasoning context
is kept in memory for the open session. Reopened sessions retain the visible
transcript and omit tool-call pairs whose provider context expired.
