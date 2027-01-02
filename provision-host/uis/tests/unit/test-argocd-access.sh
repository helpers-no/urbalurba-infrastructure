#!/bin/bash
# Access to one app (urb-agents#3091 item 3). The token itself needs a real
# ArgoCD; this holds the rules around it.
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"
if [[ -d "/mnt/urbalurbadisk/provision-host/uis" ]]; then
    UIS="/mnt/urbalurbadisk/provision-host/uis"
else
    UIS="$(cd "$SCRIPT_DIR/../.." && pwd)"
fi
if ! command -v jq >/dev/null; then echo "SKIP: no jq"; exit 0; fi
source "$UIS/lib/argocd-access.sh"
log_error() { echo "$*"; }
WORK="$(mktemp -d)"; trap 'rm -rf "$WORK"' EXIT

PROJECT=shop ROLES='[{"name":"ci","policies":[]}]'
_argocd_k() {
    case "$1 $2" in
        "get application") [[ "$3" == gone ]] && return 1; echo "$PROJECT" ;;
        "get appproject")  echo "{\"spec\":{\"roles\":$ROLES}}" ;;
        "patch appproject") echo "${*: -1}" >"$WORK/patch" ;;
    esac
}
_argocd_access_token() { echo "SECONDS=$2"; }
patch() { jq -r "$1" "$WORK/patch"; }

print_test_section "give"
out="$(argocd_access give shop --days 2)"
start_test "a token, for the days asked"
[[ "$out" == *SECONDS=172800* ]] && pass_test || fail_test "$out"
start_test "the role allows get, logs and restart of this app only"
[[ "$(patch '.spec.roles[] | select(.name=="developer") | .policies | length')" == 3 ]] \
    && [[ -z "$(patch '.spec.roles[] | select(.name=="developer") | .policies[]' | grep -v ', shop/shop, allow$')" ]] \
    && pass_test || fail_test "$(patch .)"
start_test "another role is kept"
[[ "$(patch '[.spec.roles[].name] | join(",")')" == "ci,developer" ]] && pass_test || fail_test "$(patch .)"
start_test "a role that is there is not written again"
rm -f "$WORK/patch"; ROLES='[{"name":"developer"}]'; argocd_access give shop >/dev/null
[[ ! -f "$WORK/patch" ]] && pass_test || fail_test "rewritten"

print_test_section "take"
argocd_access take shop >/dev/null
start_test "the role and the record of its tokens go"
[[ "$(patch '.spec.roles | length')" == 0 && "$(patch '.status.jwtTokensByRole | has("developer")')" == true ]] \
    && pass_test || fail_test "$(patch .)"

print_test_section "refusals"
start_test "an app in a shared project gets nothing"
PROJECT=default; rm -f "$WORK/patch"
argocd_access give shop >/dev/null && fail_test "given" || { [[ ! -f "$WORK/patch" ]] && pass_test || fail_test "patched"; }
PROJECT=shop
start_test "no such app, a bad name, bad days"
argocd_access give gone >/dev/null || argocd_access give 'a;b' >/dev/null || argocd_access give shop --days 0 >/dev/null \
    && fail_test "accepted" || pass_test
print_summary
