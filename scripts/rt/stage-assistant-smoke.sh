#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

if [[ $# != 2 && ( $# != 3 || $3 != --openai-probe ) ]]; then
  echo "Usage: stage-assistant-smoke.sh ASSISTANT_CHECKOUT PORTABLE_STAGE [--openai-probe]" >&2
  exit 2
fi
repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
assistant=$(realpath "$1")
stage=$(realpath "$2")
plugin="$stage/user/plugins/assistant"
test -f "$stage/data/core/start.lua"
test ! -e "$plugin"
if [[ $# == 3 ]]; then
  test -f "$stage/data/core/http.lua"
else
  test ! -e "$stage/data/core/http.lua"
fi

read -r pin patch digest < <(python3 - "$repo/docs/rt/sources.lock.json" <<'PY'
import json
import sys
with open(sys.argv[1], encoding="utf-8") as lock:
    assistant = json.load(lock)["assistant"]
    patch, = assistant["rt_patches"]
    print(assistant["commit"], patch["path"], patch["sha256"])
PY
)
[[ $(git -C "$assistant" rev-parse HEAD) == "$pin" ]]
printf '%s  %s\n' "$digest" "$repo/$patch" | sha256sum --check --status
mkdir -p "$plugin" "$stage/evidence"
git -C "$assistant" archive "$pin" |
  tar -x -C "$plugin" --exclude=tests --exclude=live_tests
git -C "$plugin" apply "$repo/$patch"
printf 'Assistant: %s\nCompatibility patch SHA-256: %s\n' \
  "$pin" "$digest" > "$stage/evidence/ASSISTANT-INFO.txt"
if [[ $# == 3 ]]; then
  cp "$repo/tests/rt/openai-probe/rt_openai_probe.lua" "$stage/user/plugins/"
  cp "$repo/tests/rt/openai-probe/README-OPENAI.txt" "$stage/"
  cp "$repo/tests/rt/openai-probe/openai-tls.lua" "$stage/evidence/"
  printf 'Provider: OpenAI Responses API, in-memory session key, approved public fixture read\n' >> "$stage/evidence/ASSISTANT-INFO.txt"
else
  cp "$repo/tests/rt/assistant-smoke/rt_assistant_smoke.lua" "$stage/user/plugins/"
  cp "$repo/tests/rt/assistant-smoke/README-ASSISTANT.txt" "$stage/"
  cp "$repo/tests/rt/assistant-smoke/session.lua" "$stage/evidence/assistant-session.lua"
  printf 'Provider: offline fixture\n' >> "$stage/evidence/ASSISTANT-INFO.txt"
fi
