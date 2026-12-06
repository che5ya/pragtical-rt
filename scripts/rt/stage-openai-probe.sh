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
mkdir -p "$stage/LICENSES"
# The Debian package's Mozilla directory excludes host and enterprise CAs.
export LC_ALL=C
cat "$tmp/$certdir/"*.crt > "$stage/data/cacert.pem"
cp "$tmp/usr/share/doc/ca-certificates/copyright" "$stage/LICENSES/cacert-Debian.txt"
printf 'Trust source: Debian ca-certificates %s\nSource SHA-256: %s\n' "$version" "$digest" \
  > "$stage/evidence/CA-INFO.txt"
