#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

if [[ $# -ne 3 ]]; then
  echo "Usage: test-assistant.sh PRAGTICAL ASSISTANT_CHECKOUT LOG_DIRECTORY" >&2
  exit 2
fi
editor=$(realpath "$1")
source=$(realpath "$2")
mkdir -p "$3"
logs=$(realpath "$3")
cd "$source"
shopt -s nullglob
suites=(tests/*.lua)
if (( ${#suites[@]} == 0 )); then
  echo "No Assistant suites found in $source" >&2
  exit 2
fi

export SDL_VIDEO_DRIVER=dummy SDL_AUDIO_DRIVER=dummy
status=0
for suite in "${suites[@]}"; do
  log="$logs/${suite##*/}.log"
  if ! timeout -k 5s 30s tini -s -- stdbuf -oL -eL "$editor" test "$suite" > "$log" 2>&1; then
    status=1
    printf 'Failed or timed out: %s (see %s)\n' "$suite" "$log" >&2
  fi
  if ! summary=$(grep -E 'Ran [1-9][0-9]* tests? in 1 files?: ' "$log"); then
    status=1
    printf 'No complete test summary: %s\n' "$suite" >&2
  else
    printf '%s %s\n' "$suite" "$summary"
  fi
done
exit "$status"
