#!/bin/bash
# A pull that goes backwards is recorded; 'pull --help' does not pull (urb-agents#3131).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
if [[ ! -f "$ROOT/uis" ]]; then echo "SKIP: no host wrapper here"; exit 0; fi
fail=0
check() { if eval "$2"; then echo "PASS: $1"; else echo "FAIL: $1"; fail=1; fi; }
W="$(mktemp -d)"; trap 'rm -rf "$W"' EXIT

eval "$(sed -n '/^_record_if_older() {/,/^}/p' "$ROOT/uis")"
log_warn() { echo "$*"; }
docker() { echo "repo@sha256:abc"; }
IMAGE=img; SCRIPT_DIR="$W"
check "backwards is said" "_record_if_older 1.6.300 1.6.271 | grep -q BACKWARDS"
check "and recorded with the digest" "grep -q '1.6.300 to 1.6.271 (repo@sha256:abc)' '$W/uis-older-image.log'"
check "forwards is quiet" "[[ -z \$(_record_if_older 1.6.9 1.6.10) ]]"
check "unchanged is quiet" "[[ -z \$(_record_if_older 1.6.10 1.6.10) ]]"

# The real script, with a docker that records whether it was asked to pull.
mkdir "$W/bin"; printf '#!/bin/sh\necho "$@" >>"%s/docker.log"\n' "$W" >"$W/bin/docker"; chmod +x "$W/bin/docker"
cp "$ROOT/uis" "$W/uis"
out=$(cd "$W" && PATH="$W/bin:$PATH" ./uis pull --help 2>&1); rc=$?
check "pull --help shows usage" "[[ $rc -eq 0 && \"\$out\" == *'uis pull --check'* ]]"
check "and pulls nothing" "! grep -q '^pull' '$W/docker.log' 2>/dev/null"
exit $fail
