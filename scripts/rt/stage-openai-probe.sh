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
cp "$validation/README-M4.txt" "$stage/"
sed 's/$/\r/' "$validation/Run-M4-Validation.cmd" > "$stage/Run-M4-Validation.cmd"
printf 'Fixture A\nstate: pending\n' > "$stage/smoke-project/m4-a.txt"
printf 'Fixture B\nstate: pending\n' > "$stage/smoke-project/m4-b.txt"
if [[ ${PRAGTICAL_RT_STAGE_M5:-0} == 1 ]]; then
  m5="$repo/tests/rt/m5-smoke"
  mkdir -p "$stage/evidence/m5"
  cp "$m5/rt_chatgpt_plan.lua" "$stage/user/plugins/"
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
