#!/usr/bin/env bash
# SPDX-License-Identifier: MIT
set -euo pipefail

if [[ $# != 3 ]]; then
  echo "Usage: stage-openai-probe.sh ASSISTANT_CHECKOUT PORTABLE_STAGE CA_CERTIFICATES_DEB" >&2
  exit 2
fi

repo=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
stage=$(realpath "$2")
deb=$(realpath "$3")
read -r version digest certdir < <(python3 - "$repo/docs/rt/sources.lock.json" <<'PY'
import json
import sys
with open(sys.argv[1], encoding="utf-8") as lock:
    source = json.load(lock)["ca_bundle"]
print(source["version"], source["sha256"], source["path_in_package"])
PY
)
printf '%s  %s\n' "$digest" "$deb" | sha256sum --check --status
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
dpkg-deb -x "$deb" "$tmp"
"$repo/scripts/rt/stage-assistant-smoke.sh" "$1" "$stage" --openai-probe
probe="$repo/tests/rt/openai-probe"
validation="$probe/m4-validation"
mkdir -p "$stage/user/plugins/rt_m4_validation" "$stage/evidence/m4"
cp "$validation/edit.lua" "$stage/user/plugins/rt_m4_validation/"
cp "$validation/checks.lua" "$probe/session-key.lua" "$probe/openai-tls.lua" "$stage/evidence/m4/"
if [[ ${PRAGTICAL_RT_STAGE_M6:-0} != 1 ]]; then
  cp "$validation/README-M4.txt" "$stage/"
  sed 's/$/\r/' "$validation/Run-M4-Validation.cmd" > "$stage/Run-M4-Validation.cmd"
fi
printf 'Fixture A\nstate: pending\n' > "$stage/smoke-project/m4-a.txt"
printf 'Fixture B\nstate: pending\n' > "$stage/smoke-project/m4-b.txt"
m5="$repo/tests/rt/m5-smoke"
if [[ ${PRAGTICAL_RT_STAGE_M5:-0} == 1 || ${PRAGTICAL_RT_STAGE_M6:-0} == 1 ]]; then
  cp "$m5/rt_chatgpt_plan.lua" "$stage/user/plugins/"
fi
if [[ ${PRAGTICAL_RT_STAGE_M6:-0} == 1 ]]; then
  m6="$repo/tests/rt/m6-smoke"
  mkdir -p "$stage/evidence/m6"
  cp "$repo/data/core/"{cursor_cloud,cursor_jobs}.lua "$stage/data/core/"
  cp "$m6/rt_cursor_cloud.lua" "$stage/user/plugins/"
  cp "$m6/contract.lua" "$m5/dpapi.lua" "$stage/evidence/m6/"
  cp "$m6/README-M6.txt" "$stage/"
  sed 's/$/\r/' "$m6/Run-M6-Validation.cmd" > "$stage/Run-M6-Validation.cmd"
  printf 'Provider: Cursor Cloud Agents v1 preview, explicit approval, in-memory key, DPAPI job IDs\n' >> "$stage/evidence/ASSISTANT-INFO.txt"
elif [[ ${PRAGTICAL_RT_STAGE_M5:-0} == 1 ]]; then
  mkdir -p "$stage/evidence/m5"
  cp "$m5/auth_crypto.lua" "$m5/chatgpt_oauth.lua" "$m5/dpapi.lua" "$stage/evidence/m5/"
  cp "$m5/README-M5.txt" "$stage/"
  sed 's/$/\r/' "$m5/Run-M5-Validation.cmd" > "$stage/Run-M5-Validation.cmd"
fi
mkdir -p "$stage/LICENSES"
# The Debian package's Mozilla directory excludes host and enterprise CAs.
export LC_ALL=C
cat "$tmp/$certdir/"*.crt > "$stage/data/cacert.pem"
cp "$tmp/usr/share/doc/ca-certificates/copyright" "$stage/LICENSES/cacert-Debian.txt"
printf 'Trust source: Debian ca-certificates %s\nSource SHA-256: %s\n' "$version" "$digest" \
  > "$stage/evidence/CA-INFO.txt"
