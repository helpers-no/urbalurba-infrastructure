#!/bin/bash
# uis says when ArgoCD's controller is down (urb-agents#3123).
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
source "$SCRIPT_DIR/../lib/test-framework.sh"
if [[ -d "/mnt/urbalurbadisk/provision-host/uis" ]]; then
    UIS="/mnt/urbalurbadisk/provision-host/uis"
else
    UIS="$(cd "$SCRIPT_DIR/../.." && pwd)"
fi
eval "$(sed -n '/^_argocd_warn_if_controller_down() {/,/^}/p' "$UIS/manage/uis-cli.sh")"
log_warn() { echo "$*"; }
kubectl() { [[ "$STATE" == absent ]] && return 1; echo "$STATE"; }
run() { STATE="$1"; _argocd_warn_if_controller_down x; }

print_test_section "the warning"
start_test "a controller that is down is named, with its restarts"
[[ "$(run 'false 30')" == *"restarted 30 times"* ]] && pass_test || fail_test "$(run 'false 30')"
start_test "a running one is quiet"
[[ -z "$(run 'true 30')" ]] && pass_test || fail_test "spoke"
start_test "no ArgoCD: quiet"
[[ -z "$(run absent)" ]] && pass_test || fail_test "spoke"
print_summary
