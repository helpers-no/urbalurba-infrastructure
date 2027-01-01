#!/bin/bash
# uis says so when the running container belongs to another folder, and a public
# password is warned about (urb-agents#3120).
set -u
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../../../.." && pwd)"
if [[ ! -f "$ROOT/uis" ]]; then echo "SKIP: no host wrapper here"; exit 0; fi
fail=0
check() { if eval "$2"; then echo "PASS: $1"; else echo "FAIL: $1"; fail=1; fi; }

eval "$(sed -n '/^_warn_if_container_is_from_another_folder() {/,/^}/p' "$ROOT/uis")"
log_warn() { echo "$*"; }
docker() { echo "$LABEL"; }
CONTAINER_NAME=x; SCRIPT_DIR=/here
check "another folder is named" "LABEL=/there; _warn_if_container_is_from_another_folder 2>&1 | grep -q /there"
check "the same folder is quiet" "LABEL=/here; [[ -z \$(_warn_if_container_is_from_another_folder 2>&1) ]]"
check "a container without the label is quiet" "LABEL=''; [[ -z \$(_warn_if_container_is_from_another_folder 2>&1) ]]"
check "the container is labelled when made" "grep -qF -- '--label \"uis.folder=\$SCRIPT_DIR\"' '$ROOT/uis'"

P="$(grep -o 'weak_pattern="[^"]*"' "$ROOT/provision-host/uis/lib/secrets-management.sh" | cut -d'"' -f2)"
for w in 'LocalDev@123' 'TestPassword@123' 'SecretPassword1'; do
    check "$w is warned about" "[[ '$w' =~ \$P ]]"
done
check "an own password is not" "[[ ! 'Xk3pQ9-Aa1' =~ \$P ]]"
exit $fail
